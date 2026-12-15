export type ProtoEnvironment = {
  NODE_ENV: 'development' | 'test' | 'production';
  PROTO_BACKEND_PORT: number;
  PROTO_DATABASE_URL?: string;
  PROTO_CORS_ORIGINS: string[];
  PROTO_AI_DEV_ENABLED: boolean;
  PROTO_AI_DEV_TOKEN?: string;
  OPENAI_API_KEY?: string;
  OPENAI_VISION_MODEL?: string;
  USDA_FDC_API_KEY?: string;
};

export function validateEnvironment(values: Record<string, unknown>): ProtoEnvironment {
  const mode = values.NODE_ENV ?? 'development';
  if (mode !== 'development' && mode !== 'test' && mode !== 'production') {
    throw new Error('NODE_ENV must be development, test, or production.');
  }
  const rawPort = values.PROTO_BACKEND_PORT ?? '3201';
  const port = Number(rawPort);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PROTO_BACKEND_PORT must be a valid TCP port.');
  }
  const rawUrl = values.PROTO_DATABASE_URL;
  if (rawUrl != null && (typeof rawUrl !== 'string' || rawUrl.trim() === '')) {
    throw new Error('PROTO_DATABASE_URL must be a PostgreSQL URL.');
  }
  if (mode === 'production' && !rawUrl) {
    throw new Error('PROTO_DATABASE_URL is required in production.');
  }
  if (rawUrl) {
    try {
      const url = new URL(rawUrl as string);
      if (!['postgresql:', 'postgres:'].includes(url.protocol) || !url.hostname || url.pathname.length < 2) {
        throw new Error();
      }
    } catch {
      throw new Error('PROTO_DATABASE_URL must be a PostgreSQL URL.');
    }
  }
  const originsValue = values.PROTO_CORS_ORIGINS ?? '';
  if (typeof originsValue !== 'string') throw new Error('PROTO_CORS_ORIGINS must be comma-separated origins.');
  const origins = originsValue.split(',').map((origin) => origin.trim()).filter(Boolean);
  if (origins.includes('*') || (mode === 'production' && origins.length === 0)) {
    throw new Error('Configure explicit PROTO_CORS_ORIGINS.');
  }
  for (const origin of origins) {
    try {
      const url = new URL(origin);
      if (!['http:', 'https:'].includes(url.protocol) || url.origin !== origin ||
          (mode === 'production' && url.protocol !== 'https:')) throw new Error();
    } catch {
      throw new Error('PROTO_CORS_ORIGINS contains an invalid origin.');
    }
  }
  const aiEnabled = values.PROTO_AI_DEV_ENABLED === 'true';
  if (aiEnabled && (mode !== 'development' ||
      typeof values.PROTO_AI_DEV_TOKEN !== 'string' || values.PROTO_AI_DEV_TOKEN.length < 32 ||
      typeof values.OPENAI_API_KEY !== 'string' || !values.OPENAI_API_KEY.trim() ||
      typeof values.OPENAI_VISION_MODEL !== 'string' || !values.OPENAI_VISION_MODEL.trim() ||
      typeof values.USDA_FDC_API_KEY !== 'string' || !values.USDA_FDC_API_KEY.trim())) {
    throw new Error('AI development mode requires a 32+ character access token, vision model, OpenAI key and USDA key; production is disabled.');
  }
  return {
    NODE_ENV: mode,
    PROTO_BACKEND_PORT: port,
    PROTO_DATABASE_URL: rawUrl as string | undefined,
    PROTO_CORS_ORIGINS: origins,
    PROTO_AI_DEV_ENABLED: aiEnabled,
    PROTO_AI_DEV_TOKEN: values.PROTO_AI_DEV_TOKEN as string | undefined,
    OPENAI_API_KEY: values.OPENAI_API_KEY as string | undefined,
    OPENAI_VISION_MODEL: values.OPENAI_VISION_MODEL as string | undefined,
    USDA_FDC_API_KEY: values.USDA_FDC_API_KEY as string | undefined,
  };
}
