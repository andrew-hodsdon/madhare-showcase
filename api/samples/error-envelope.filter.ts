import {
  ArgumentsHost,
  Catch,
  ExceptionFilter,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import { Response } from 'express';
import { v4 as uuidv4 } from 'uuid';

import type { ErrorEnvelopeV1 } from '@mh/types/platform';
import { getContext } from './tenant-context';

type ErrorCode = ErrorEnvelopeV1['error']['code'];

function httpExceptionToCode(ex: HttpException): ErrorCode {
  const status = ex.getStatus();
  const res = ex.getResponse();
  // class-validator failures arrive as BadRequestException with message array
  if (
    status === HttpStatus.BAD_REQUEST &&
    typeof res === 'object' &&
    res !== null &&
    'message' in res &&
    Array.isArray((res as { message: unknown }).message)
  ) {
    return 'schema_validation_error';
  }

  // UnauthorizedException with our tenant_required body
  if (status === HttpStatus.UNAUTHORIZED) {
    if (
      typeof res === 'object' &&
      res !== null &&
      'code' in res &&
      (res as { code: unknown }).code === 'tenant_required'
    ) {
      return 'tenant_required';
    }
    return 'unauthenticated';
  }

  switch (status) {
    case HttpStatus.BAD_REQUEST:
      return 'validation_error';
    case HttpStatus.NOT_FOUND:
      return 'not_found';
    case HttpStatus.CONFLICT:
      return 'conflict';
    case HttpStatus.FORBIDDEN:
      return 'forbidden';
    case HttpStatus.TOO_MANY_REQUESTS:
      return 'rate_limited';
    case HttpStatus.NOT_IMPLEMENTED:
      return 'internal_error'; // no not_implemented enum value per brief §9
    default:
      return 'internal_error';
  }
}

function extractDetails(ex: HttpException): Record<string, unknown> | undefined {
  const res = ex.getResponse();
  if (typeof res === 'object' && res !== null && 'message' in res) {
    const msg = (res as { message: unknown }).message;
    if (Array.isArray(msg)) {
      return { field_errors: msg };
    }
  }
  return undefined;
}

@Catch()
export class ErrorEnvelopeFilter implements ExceptionFilter {
  private readonly logger = new Logger(ErrorEnvelopeFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const ctx = host.switchToHttp();
    const res = ctx.getResponse<Response>();

    const correlationId = getContext()?.correlationId ?? uuidv4();

    let status = HttpStatus.INTERNAL_SERVER_ERROR;
    let code: ErrorCode = 'internal_error';
    let message = 'An unexpected error occurred.';
    let details: Record<string, unknown> | undefined;

    if (exception instanceof HttpException) {
      status = exception.getStatus();
      code = httpExceptionToCode(exception);
      const raw = exception.getResponse();
      if (typeof raw === 'string') {
        message = raw;
      } else if (typeof raw === 'object' && raw !== null && 'message' in raw) {
        const m = (raw as { message: unknown }).message;
        message = Array.isArray(m) ? 'Request validation failed.' : String(m);
      }
      details = extractDetails(exception);
    } else {
      this.logger.error(
        `[error-envelope] unhandled exception correlation_id=${correlationId}`,
        exception,
      );
    }

    const envelope: ErrorEnvelopeV1 = {
      schema_version: 'v1',
      schema_ref: 'schema://platform-engineering/platform/error-envelope@v1',
      contract_type: 'error-envelope',
      owner: 'platform-engineering',
      error: {
        code,
        message,
        correlation_id: correlationId,
        ...(details ? { details } : {}),
      },
    };

    res.status(status).json(envelope);
  }
}
