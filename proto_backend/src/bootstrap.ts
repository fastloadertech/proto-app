import 'reflect-metadata';
import { ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { json, urlencoded } from 'express';
import { AppModule } from './app.module';
import { ApiExceptionFilter } from './common/api-exception.filter';
import { ProtoEnvironment } from './config/environment';

export async function createApp() {
  const app = await NestFactory.create(AppModule, { logger: ['error', 'warn'], bodyParser: false });
  app.use(json({ limit: '3mb' }));
  app.use(urlencoded({ extended: true, limit: '100kb' }));
  const config = app.get(ConfigService<ProtoEnvironment, true>);
  const origins = config.get('PROTO_CORS_ORIGINS', { infer: true });
  app.enableCors({ origin: origins.length ? origins : false });
  app.setGlobalPrefix('api/v1');
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
  app.useGlobalFilters(new ApiExceptionFilter());
  const document = SwaggerModule.createDocument(app,
    new DocumentBuilder().setTitle('Proto API').setDescription('Milestone 1 infrastructure. Domain endpoints are planned only.')
      .setVersion('1.0').addBearerAuth().build());
  SwaggerModule.setup('api/v1/docs', app, document, { useGlobalPrefix: false });
  return app;
}
