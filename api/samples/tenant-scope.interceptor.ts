import {
  CallHandler,
  ExecutionContext,
  Inject,
  Injectable,
  NestInterceptor,
  Logger,
} from '@nestjs/common';
import { Request } from 'express';
import { Observable, from } from 'rxjs';
import { Pool, PoolClient } from 'pg';
import { firstValueFrom } from 'rxjs';

import { PG_POOL } from '../database/pg-pool.provider';
import { runWithContext } from './tenant-context';

@Injectable()
export class TenantScopeInterceptor implements NestInterceptor {
  private readonly logger = new Logger(TenantScopeInterceptor.name);

  constructor(@Inject(PG_POOL) private readonly pool: Pool) {}

  intercept(ctx: ExecutionContext, next: CallHandler): Observable<unknown> {
    const req = ctx.switchToHttp().getRequest<Request>();
    const tenantId = req.tenantId!;
    const correlationId = (req.headers['x-correlation-id'] as string) ?? '';

    return from(this.runInTx(tenantId, correlationId, next));
  }

  private async runInTx(
    tenantId: string,
    correlationId: string,
    next: CallHandler,
  ): Promise<unknown> {
    let client: PoolClient | undefined;
    try {
      client = await this.pool.connect();
      await client.query('BEGIN');
      // SET LOCAL does not support parameterized queries; use set_config() instead.
      // The third parameter `true` makes it LOCAL to the transaction.
      await client.query('SELECT set_config($1, $2, true)', ['app.tenant_id', tenantId]);

      // Run the route handler inside the AsyncLocalStorage context so that
      // all downstream repo calls share this client and the RLS setting.
      const result = await new Promise<unknown>((resolve, reject) => {
        runWithContext({ tenantId, correlationId, pgClient: client }, () => {
          firstValueFrom(next.handle()).then(resolve).catch(reject);
        });
      });

      await client.query('COMMIT');
      client.release();
      return result;
    } catch (err) {
      this.logger.error(
        `[tenant-scope] tx error tenant=${tenantId} correlation_id=${correlationId}`,
        err,
      );
      if (client) {
        try {
          await client.query('ROLLBACK');
        } finally {
          client.release();
        }
      }
      throw err;
    }
  }
}
