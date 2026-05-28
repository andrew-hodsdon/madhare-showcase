import {
  Body,
  Controller,
  Get,
  HttpCode,
  NotFoundException,
  Param,
  Post,
  Query,
  Res,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { ApiOperation, ApiQuery, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';

import type {
  ResponseDocIngestV1,
  ResponseDocBulkIngestAcceptedV1,
  ResponseIngestJobStatusV1,
  ResponseIngestJobItemsV1,
} from '@mh/types/docs';
import { SessionGuard } from '../auth/session.guard';
import { PermissionsGuard, RequirePermission } from '../auth/permissions.guard';
import { TenantScopeInterceptor } from '../common/tenant-scope.interceptor';
import { BulkIngestService } from './bulk-ingest.service';
import { DocsService } from './docs.service';
import { RequestDocBulkIngestDto } from './dto/request-doc-bulk-ingest.dto';
import { RequestDocIngestDto } from './dto/request-doc-ingest.dto';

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
  @HttpCode(200) // dynamically overridden to 201 via res.status() when outcome === 'created'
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
    const result = await this.bulkIngestService.enqueue(dto);
    res.status(202);
    return result;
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
    const parsedPageSize = pageSize ? Math.min(Number(pageSize), 500) : 100;
    const afterIndex = afterCursor
      ? Number(Buffer.from(afterCursor, 'base64').toString('utf-8'))
      : undefined;

    const result = await this.bulkIngestService.getJobItems(jobId, parsedPageSize, afterIndex);
    if (!result) {
      throw new NotFoundException({
        code: 'not_found',
        message: `ingest job ${jobId} not found`,
      });
    }
    return result;
  }
}
