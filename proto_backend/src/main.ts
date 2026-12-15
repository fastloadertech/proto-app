import { ConfigService } from '@nestjs/config';
import { createApp } from './bootstrap';
import { ProtoEnvironment } from './config/environment';

async function main(): Promise<void> {
  const app = await createApp();
  const config = app.get(ConfigService<ProtoEnvironment, true>);
  await app.listen(config.get('PROTO_BACKEND_PORT', { infer: true }));
}

void main();
