import { ArgumentsHost, Catch, ExceptionFilter, HttpException, HttpStatus } from '@nestjs/common';
import { Request, Response } from 'express';

@Catch()
export class ApiExceptionFilter implements ExceptionFilter {
  catch(error: unknown, host: ArgumentsHost): void {
    const response = host.switchToHttp().getResponse<Response>();
    const request = host.switchToHttp().getRequest<Request>();
    const status = error instanceof HttpException ? error.getStatus() : HttpStatus.INTERNAL_SERVER_ERROR;
    const raw = error instanceof HttpException ? error.getResponse() : null;
    const value = raw && typeof raw === 'object' ? raw as Record<string, unknown> : {};
    const message = status >= 500 ? 'Internal server error' :
      Array.isArray(value.message) ? value.message.filter((item): item is string => typeof item === 'string') :
      typeof value.message === 'string' ? value.message :
      error instanceof HttpException ? error.message : 'Request failed';
    response.status(status).json({
      error: {
        code: status >= 500 ? 'INTERNAL_ERROR' : status === 400 ? 'VALIDATION_ERROR' : 'HTTP_ERROR',
        message,
        statusCode: status,
      },
      path: request.path,
      timestamp: new Date().toISOString(),
    });
  }
}
