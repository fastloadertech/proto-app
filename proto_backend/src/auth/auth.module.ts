import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { ProtoAuthGuard } from './auth.guard';

@Module({ providers: [{ provide: APP_GUARD, useClass: ProtoAuthGuard }] })
export class AuthModule {}
