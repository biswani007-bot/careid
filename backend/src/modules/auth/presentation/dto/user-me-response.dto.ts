import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class UserMeResponseDto {
  @ApiProperty({ example: 'user-uuid-v4', description: 'User identifier' })
  id!: string;

  @ApiProperty({ example: 'admin@careid.test', description: 'User email address', required: false })
  email?: string;

  @ApiProperty({ example: '+14155552671', description: 'User phone number' })
  phone!: string;

  @ApiPropertyOptional({ example: '/api/v1/auth/photo/file/admin-123.png', description: 'Persisted profile photo URL' })
  avatarUrl?: string;

  @ApiProperty({ example: 'ACTIVE', description: 'User account status' })
  status!: string;

  @ApiProperty({ example: ['PATIENT'], description: 'Assigned roles' })
  roles!: string[];

  @ApiProperty({ example: ['read:profile', 'write:profile'], description: 'Assigned permission claims' })
  permissions!: string[];
}
