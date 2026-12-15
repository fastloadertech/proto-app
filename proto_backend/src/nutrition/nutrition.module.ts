import { Module } from '@nestjs/common';
import { RecognitionController } from './recognition.controller';
import { OpenAiVisionProvider, RecognitionService, UsdaCompositionProvider } from './recognition.service';

@Module({controllers: [RecognitionController], providers: [
  OpenAiVisionProvider, UsdaCompositionProvider, RecognitionService,
]})
export class NutritionModule {}
