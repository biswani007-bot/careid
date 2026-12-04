import { ArgumentsHost, Catch, ExceptionFilter, HttpException } from '@nestjs/common';
import { Request, Response } from 'express';
import { redactSensitiveUrl } from '@common/utils/log-redaction.util';

@Catch(HttpException)
export class QrExceptionFilter implements ExceptionFilter {
  catch(exception: HttpException, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse<Response>();
    const request = ctx.getRequest<Request>();
    const status = exception.getStatus();
    const resPayload = exception.getResponse() as any;
    const isProduction = process.env.NODE_ENV === 'production';

    const message =
      status < 500
        ? typeof resPayload === 'object' && resPayload?.message
          ? resPayload.message
          : exception.message
        : isProduction
          ? 'An unexpected internal server error occurred.'
          : typeof resPayload === 'object' && resPayload?.message
            ? resPayload.message
            : exception.message;

    const code =
      typeof resPayload === 'object' && resPayload
        ? resPayload.code || resPayload.errorCode
        : undefined;
    const errorCode =
      typeof resPayload === 'object' && resPayload
        ? resPayload.errorCode || resPayload.code
        : undefined;

    const sanitizedPath = redactSensitiveUrl(request.url);

    response.status(status).json({
      success: false,
      statusCode: status,
      error: exception.name,
      message,
      ...(code ? { code } : {}),
      ...(errorCode ? { errorCode } : {}),
      meta: {
        timestamp: new Date().toISOString(),
        path: sanitizedPath,
        traceId: (request.headers['x-trace-id'] as string) || undefined,
      },
    });
  }
}
