"""Capture the isolated fitness fixture at exact mobile viewport sizes.

Serve build/web on 127.0.0.1:8765 after building fitness_visual_fixture.dart.
Uses Chrome DevTools Protocol and Python's standard library only.
"""

import base64
import json
from pathlib import Path
import secrets
import socket
import struct
import subprocess
import tempfile
import time
from urllib.request import urlopen


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "docs" / "mobile-visual"
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
BASE_URL = "http://127.0.0.1:8765"


class DevTools:
    def __init__(self, url):
        authority, path = url.removeprefix("ws://").split("/", 1)
        host, port = authority.split(":")
        self.sock = socket.create_connection((host, int(port)), timeout=20)
        key = base64.b64encode(secrets.token_bytes(16)).decode()
        self.sock.sendall(
            (f"GET /{path} HTTP/1.1\r\nHost: {authority}\r\n"
             "Upgrade: websocket\r\nConnection: Upgrade\r\n"
             f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n"
             "Origin: http://localhost\r\n\r\n").encode()
        )
        response = b""
        while b"\r\n\r\n" not in response:
            response += self.sock.recv(4096)
        if b" 101 " not in response.split(b"\r\n", 1)[0]:
            raise RuntimeError(response.decode(errors="replace"))
        self.buffer = response.split(b"\r\n\r\n", 1)[1]
        self.index = 0

    def read(self, count):
        while len(self.buffer) < count:
            self.buffer += self.sock.recv(65536)
        result, self.buffer = self.buffer[:count], self.buffer[count:]
        return result

    def message(self):
        first, second = self.read(2)
        size = second & 127
        if size == 126:
            size = struct.unpack("!H", self.read(2))[0]
        elif size == 127:
            size = struct.unpack("!Q", self.read(8))[0]
        mask = self.read(4) if second & 128 else None
        data = self.read(size)
        if mask:
            data = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
        if first & 15 == 8:
            raise RuntimeError("Chrome closed DevTools")
        return json.loads(data)

    def call(self, method, params=None):
        self.index += 1
        data = json.dumps({"id": self.index, "method": method,
                           "params": params or {}}).encode()
        mask = secrets.token_bytes(4)
        size = len(data)
        if size < 126:
            header = bytes([129, 128 | size])
        elif size < 65536:
            header = bytes([129, 254]) + struct.pack("!H", size)
        else:
            header = bytes([129, 255]) + struct.pack("!Q", size)
        self.sock.sendall(header + mask +
                          bytes(b ^ mask[i % 4] for i, b in enumerate(data)))
        while True:
            reply = self.message()
            if reply.get("id") == self.index:
                if "error" in reply:
                    raise RuntimeError(reply["error"])
                return reply.get("result", {})


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(
        prefix="proto-visual-", ignore_cleanup_errors=True
    ) as profile:
        chrome = subprocess.Popen(
            [CHROME, "--headless=new", "--disable-gpu", "--disable-gpu-sandbox",
             "--use-angle=swiftshader", "--hide-scrollbars", "--no-first-run",
             "--remote-allow-origins=*", "--remote-debugging-port=0",
             f"--user-data-dir={profile}", "about:blank"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        try:
            port_file = Path(profile) / "DevToolsActivePort"
            for _ in range(100):
                if port_file.exists():
                    break
                if chrome.poll() is not None:
                    raise RuntimeError("Chrome exited before DevTools started")
                time.sleep(0.1)
            else:
                raise RuntimeError("DevTools did not start")
            port = port_file.read_text().splitlines()[0]
            pages = json.load(urlopen(f"http://127.0.0.1:{port}/json/list"))
            page = next(item for item in pages if item["type"] == "page")
            cdp = DevTools(page["webSocketDebuggerUrl"])
            try:
                cdp.call("Page.enable")
                # The first CanvasKit boot is slower than later navigations.
                cdp.call("Page.navigate", {
                    "url": f"{BASE_URL}/?screen=activity",
                })
                time.sleep(20)
                for width, height in [(360, 800), (390, 844),
                                      (412, 915), (430, 932)]:
                    cdp.call("Emulation.setDeviceMetricsOverride", {
                        "width": width, "height": height,
                        "deviceScaleFactor": 1, "mobile": True,
                    })
                    for screen in ["activity", "nutrition", "workouts", "health"]:
                        cdp.call("Page.navigate", {
                            "url": f"{BASE_URL}/?screen={screen}",
                        })
                        time.sleep(4)
                        png = cdp.call("Page.captureScreenshot", {
                            "format": "png", "fromSurface": True,
                        })["data"]
                        if len(png) < 10000:
                            time.sleep(3)
                            png = cdp.call("Page.captureScreenshot", {
                                "format": "png", "fromSurface": True,
                            })["data"]
                        if len(png) < 10000:
                            raise RuntimeError(f"Screen did not render: {screen} {width}x{height}")
                        metrics = cdp.call("Runtime.evaluate", {
                            "expression": "({width: innerWidth, height: innerHeight})",
                            "returnByValue": True,
                        })["result"]["value"]
                        if metrics != {"width": width, "height": height}:
                            raise RuntimeError(f"Wrong CSS viewport: {metrics}")
                        target = OUTPUT / f"{screen}-{width}x{height}.png"
                        pixels = base64.b64decode(png)
                        if struct.unpack(">II", pixels[16:24]) != (width, height):
                            raise RuntimeError(f"Wrong PNG dimensions: {target}")
                        target.write_bytes(pixels)
                        print(target.name, target.stat().st_size)
                        if width == 390:
                            cdp.call("Input.dispatchMouseEvent", {
                                "type": "mouseWheel", "x": 200, "y": 680,
                                "deltaX": 0, "deltaY": 560,
                            })
                            time.sleep(1)
                            detail = cdp.call("Page.captureScreenshot", {
                                "format": "png", "fromSurface": True,
                            })["data"]
                            detail_target = OUTPUT / f"{screen}-details-390x844.png"
                            detail_target.write_bytes(base64.b64decode(detail))
                            print(detail_target.name, detail_target.stat().st_size)
                for name, query in {
                    "activity-disconnected": "screen=activity&source=disconnected",
                    "activity-active": "screen=activity&activity=active",
                    "workouts-active": "screen=workouts&workout=active",
                }.items():
                    cdp.call("Emulation.setDeviceMetricsOverride", {
                        "width": 390, "height": 844,
                        "deviceScaleFactor": 1, "mobile": True,
                    })
                    cdp.call("Page.navigate", {"url": f"{BASE_URL}/?{query}"})
                    time.sleep(3)
                    png = cdp.call("Page.captureScreenshot", {
                        "format": "png", "fromSurface": True,
                    })["data"]
                    target = OUTPUT / f"{name}-390x844.png"
                    target.write_bytes(base64.b64decode(png))
                    print(target.name, target.stat().st_size)
                    if name.startswith("activity-"):
                        cdp.call("Input.dispatchMouseEvent", {
                            "type": "mouseWheel", "x": 200, "y": 680,
                            "deltaX": 0, "deltaY": 480,
                        })
                        time.sleep(1)
                        detail = cdp.call("Page.captureScreenshot", {
                            "format": "png", "fromSurface": True,
                        })["data"]
                        detail_target = OUTPUT / f"{name}-details-390x844.png"
                        detail_target.write_bytes(base64.b64decode(detail))
                        print(detail_target.name, detail_target.stat().st_size)
            finally:
                cdp.sock.close()
        finally:
            chrome.terminate()
            try:
                chrome.wait(timeout=10)
            except subprocess.TimeoutExpired:
                chrome.kill()


if __name__ == "__main__":
    main()
