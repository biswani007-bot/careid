import {
  Controller,
  Get,
  Headers,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Req,
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors,
  Body,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { AuthGuard } from '@nestjs/passport';
import {
  ApiBearerAuth,
  ApiConsumes,
  ApiOperation,
  ApiParam,
  ApiResponse as SwaggerResponse,
  ApiTags,
} from '@nestjs/swagger';
import { DirectReportService } from '../../application/use-cases/direct-report.service';
import {
  CreateDirectReportDto,
  DirectReportResponseDto,
} from '../dto/direct-report.dto';
import { DIRECT_REPORT_MAX_BYTES } from '../../application/utils/direct-report-validation.util';

@ApiTags('Direct Reports')
@Controller(['medical-records/direct-reports', 'records/direct-reports'])
@UseGuards(AuthGuard('jwt'))
@ApiBearerAuth('JWT-Auth')
export class DirectReportController {
  constructor(private readonly directReportService: DirectReportService) {}

  @Post()
  @UseInterceptors(
    FileInterceptor('file', {
      limits: { fileSize: DIRECT_REPORT_MAX_BYTES },
    }),
  )
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: 'Upload a direct patient report (DICOM, PDF, or image)' })
  @ApiConsumes('multipart/form-data')
  @SwaggerResponse({ status: 201, type: DirectReportResponseDto })
  async uploadDirectReport(
    @Req() req: any,
    @Body() dto: CreateDirectReportDto,
    @UploadedFile() file: any,
    @Headers('idempotency-key') idempotencyKey?: string,
  ): Promise<DirectReportResponseDto> {
    const userId = req.user?.id || req.user?.userId;
    return this.directReportService.uploadDirectReport(
      userId,
      dto,
      file,
      idempotencyKey,
    );
  }

  @Get(':id/original')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Download authenticated original direct report file' })
  @ApiParam({ name: 'id', description: 'DirectReportUpload UUID' })
  async getOriginalReport(
    @Req() req: any,
    @Param('id') id: string,
    @Res() res: any,
  ): Promise<void> {
    const userId = req.user?.id || req.user?.userId;
    const result = await this.directReportService.getOriginalReport(userId, id);

    const safeFileName = result.fileName.replace(/["\\\r\n]/g, '_');
    const disposition = result.isDicom
      ? `attachment; filename="${safeFileName}"`
      : `inline; filename="${safeFileName}"`;

    res.setHeader('Cache-Control', 'private, no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Content-Type', result.contentType);
    res.setHeader('Content-Disposition', disposition);
    if (result.fileSize > 0) {
      res.setHeader('Content-Length', String(result.fileSize));
    }

    result.stream.pipe(res);
  }
}
