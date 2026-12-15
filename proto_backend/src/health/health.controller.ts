import { Controller, Get } from '@nestjs/common';
import { ApiOkResponse, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../common/public.decorator';

@ApiTags('Infrastructure')
@Controller('health')
export class HealthController {
  @Get()
  @Public()
  @ApiOperation({ summary: 'Process liveness; does not check a database connection' })
  @ApiOkResponse({ schema: { example: { data: { service: 'proto-api', status: 'ok' } } } })
  health(): { data: { service: string; status: string } } {
    return { data: { service: 'proto-api', status: 'ok' } };
  }
}
