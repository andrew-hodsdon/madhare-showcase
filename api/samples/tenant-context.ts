import { AsyncLocalStorage } from 'async_hooks';

import type { PoolClient } from 'pg';

export interface TenantContext {
  tenantId: string;
  correlationId: string;
  pgClient?: PoolClient;
}

const storage = new AsyncLocalStorage<TenantContext>();

export function runWithContext<T>(ctx: TenantContext, fn: () => T): T {
  return storage.run(ctx, fn);
}

export function getContext(): TenantContext | undefined {
  return storage.getStore();
}
