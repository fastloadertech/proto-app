import { Body, Controller, ForbiddenException, HttpCode, HttpException, HttpStatus,
  Post, Req, UnauthorizedException,
  ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { timingSafeEqual } from 'node:crypto';
import type { Request } from 'express';
import { Public } from '../common/public.decorator';
import { ProtoEnvironment } from '../config/environment';
import { RecognitionService, validateImage } from './recognition.service';

@Controller('nutrition')
export class RecognitionController {
  constructor(private readonly config: ConfigService<ProtoEnvironment, true>,
    private readonly recognition: RecognitionService) {}
  private readonly requests = new Map<string, number[]>();

  @Post('recognize')
  @Public()
  @HttpCode(HttpStatus.OK)
  async recognize(@Req() request: Request,
      @Body() body: Record<string, unknown>): Promise<{data: {items: unknown[]}}> {
    if (!this.config.get('PROTO_AI_DEV_ENABLED', {infer: true})) {
      throw new ServiceUnavailableException('Development AI recognition is disabled.');
    }
    const ip = request.socket.remoteAddress ?? '';
    if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(ip)) {
      throw new ForbiddenException('Development AI is available from localhost only.');
    }
    const expected = this.config.get('PROTO_AI_DEV_TOKEN', {infer: true}) ?? '';
    const supplied = request.header('X-Proto-AI-Dev-Token') ?? '';
    const a = Buffer.from(expected); const b = Buffer.from(supplied);
    if (a.length === 0 || a.length !== b.length || !timingSafeEqual(a, b)) {
      throw new UnauthorizedException('Invalid development access token.');
    }
    const now = Date.now();
    const recent = (this.requests.get(ip) ?? []).filter((time) => now - time < 3600000);
    if (recent.length >= 5) throw new HttpException('Five AI requests per hour per process.', HttpStatus.TOO_MANY_REQUESTS);
    const {bytes, mime} = validateImage(body?.imageBase64, body?.mimeType);
    recent.push(now); this.requests.set(ip, recent);
    return {data: {items: await this.recognition.recognize(bytes, mime)}};
  }
}
