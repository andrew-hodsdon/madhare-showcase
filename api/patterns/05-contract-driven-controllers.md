# Pattern 05 — Contract-driven controllers

Every controller in `mh-api` follows the same shape:

```ts
@ApiTags('docs')
@Controller('v1/docs')
@UseGuards(SessionGuard, PermissionsGuard)
@RequirePermission('ingest:dispatch')
export class DocsController {
  constructor(
    private readonly docsService: DocsService,
    private readonly bulkIngestService: BulkIngestService,
  ) {}

  @Post('ingest')
  @UseInterceptors(TenantScopeInterceptor)
  @HttpCode(200)
  @ApiOperation({ summary: 'Ingest a single governed document (sync).' })
  async ingest(
    @Body() dto: RequestDocIngestDto,
    @Res({ passthrough: true }) res: Response,
  ): Promise<ResponseDocIngestV1> {
    const { body, statusCode } = await this.docsService.ingest(dto);
    res.status(statusCode);
    return body;
  }

  @Post('bulk-ingest')
  @UseInterceptors(TenantScopeInterceptor)
  @HttpCode(202)
  @ApiOperation({ summary: 'Enqueue a bulk doc-ingest job (async). Returns 202 with job_id.' })
  async bulkIngest(
    @Body() dto: RequestDocBulkIngestDto,
    @Res({ passthrough: true }) res: Response,
  ): Promise<ResponseDocBulkIngestAcceptedV1> {
    return this.bulkIngestService.enqueue(dto);
  }

  @Get('ingest-jobs/:job_id')
  @ApiOperation({ summary: 'Poll the status of a bulk doc-ingest job.' })
  async getJobStatus(@Param('job_id') jobId: string): Promise<ResponseIngestJobStatusV1> {
    const status = await this.bulkIngestService.getJobStatus(jobId);
    if (!status) {
      throw new NotFoundException({
        code: 'not_found',
        message: `ingest job ${jobId} not found`,
      });
    }
    return status;
  }

  @Get('ingest-jobs/:job_id/items')
  @ApiOperation({ summary: 'Get per-item state for a bulk doc-ingest job (cursor-paged).' })
  @ApiQuery({ name: 'page_size', required: false, type: Number })
  @ApiQuery({ name: 'after_cursor', required: false, type: String })
  async getJobItems(
    @Param('job_id') jobId: string,
    @Query('page_size') pageSize?: string,
    @Query('after_cursor') afterCursor?: string,
  ): Promise<ResponseIngestJobItemsV1> {
    // ...
  }
}
```

Full controller in [`samples/docs.controller.ts`](../samples/docs.controller.ts).

## Five things this shows

### 1. DTOs and response types come from `canonical/schemas/`

`RequestDocIngestDto` is the request shape; `ResponseDocIngestV1` is the
response shape. Both are derived from YAML schemas in
`canonical/schemas/` via codegen. The web app and the agent SDK import
the **same generated types**. The API and the client cannot disagree
about the wire shape.

This is the "contract first" posture from
[ADR-0035](../../infrastructure/architecture-decisions/adr-0035-uri-namespace.md):
every wire shape has a `schema_ref` URI; codegen produces TS types from
the schema; the controller's `Promise<ResponseDocIngestV1>` return type
is exactly the shape the contract promises.

### 2. Guards are decorator-stacked

The `@UseGuards(SessionGuard, PermissionsGuard)` line runs both guards
in order:

- `SessionGuard` resolves the principal (cookie session JWT OR Google
  OIDC agent token) and sets `req.principal` + `req.tenantId`.
- `PermissionsGuard` reads `@RequirePermission(...)` metadata from the
  route and checks `req.principal.permissions`.

The order matters — guard composition is a stack, not a fan-out.
Permissions can't be checked before authentication.

### 3. `TenantScopeInterceptor` is per-route

The tenant interceptor isn't on every route. It's on the routes that
**actually touch tenant-scoped data** — the writes (`POST /ingest`,
`POST /bulk-ingest`). Read-only metadata routes (`GET /ingest-jobs/:id`)
don't need the wrapping transaction because they're keyed by `job_id`
directly and `job_id` is tenant-scoped at insert time.

This is a tradeoff: the read-only paths give up the RLS belt-and-suspenders
for routes where the path parameter is already tenant-scoped. The runtime
role still has no `BYPASSRLS`, so even those routes can't leak.

### 4. Async dispatch via 202 + job id

Bulk ingest is async. The pattern:

- `POST /bulk-ingest` returns **202** with a `job_id`. The service has
  enqueued the work but not done it.
- `GET /ingest-jobs/:job_id` returns the current status (`queued`,
  `running`, `succeeded`, `failed`).
- `GET /ingest-jobs/:job_id/items` returns per-item state, cursor-paged.

The cursor is base64-encoded — the API doesn't expose the page index as a
plain integer. Callers can't construct cursors themselves; they only
forward the one the previous page returned.

### 5. HTTP status mismatches handled cleanly

`@HttpCode(200)` is the *default* status; the service can override to
`201` (created) via `res.status()`. The `@Res({ passthrough: true })`
flag lets Nest still serialize the response body normally. This is
worth noting because the obvious pattern (return both body and status
from the service) ends up duplicated everywhere; `passthrough: true`
keeps the return type clean (`Promise<ResponseDocIngestV1>`).

## OpenAPI generation

`@nestjs/swagger`'s `ApiTags`, `ApiOperation`, `ApiQuery` decorators
produce OpenAPI 3.1 metadata. The build pipeline:

1. Builds the app in "OpenAPI-only" mode.
2. Walks the decorators and DTOs to produce `openapi.json`.
3. Diffs against the previous `openapi.json` in CI.
4. Posts the diff to the PR.

Breaking changes to the OpenAPI surface are caught at PR review, not at
the first client incident.

## See also

- [`samples/docs.controller.ts`](../samples/docs.controller.ts) — the full controller
- [Pattern 02 — error envelope](./02-error-envelope.md)
- [Pattern 03 — tenancy propagation](./03-tenancy-propagation.md)
