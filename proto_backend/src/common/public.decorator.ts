import { SetMetadata } from '@nestjs/common';

export const IS_PUBLIC = 'proto:isPublic';
export const Public = () => SetMetadata(IS_PUBLIC, true);
