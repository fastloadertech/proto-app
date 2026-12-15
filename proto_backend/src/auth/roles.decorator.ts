import { SetMetadata } from '@nestjs/common';

export enum ProtoRole { CUSTOMER = 'CUSTOMER', ADMIN = 'ADMIN' }
export const ROLES_KEY = 'proto:roles';
export const Roles = (...roles: ProtoRole[]) => SetMetadata(ROLES_KEY, roles);
