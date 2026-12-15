import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AuthModule } from './auth/auth.module';
import { validateEnvironment } from './config/environment';
import { HealthModule } from './health/health.module';
import { ActivityModule, CommerceModule, DashboardModule, NotificationsModule, NutritionModule, UsersModule, WorkoutsModule } from './modules/domain-modules';

@Module({ imports: [
  ConfigModule.forRoot({ isGlobal: true, envFilePath: '.env', validate: validateEnvironment }),
  AuthModule, HealthModule, UsersModule, CommerceModule, ActivityModule,
  WorkoutsModule, NutritionModule, DashboardModule, NotificationsModule,
] })
export class AppModule {}
