import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNotEmpty, IsOptional, IsString, IsBoolean } from 'class-validator';

export class CreateSpeciesDto {
  @ApiProperty({ example: 'RABBIT' })
  @IsNotEmpty()
  @IsString()
  name!: string;

  @ApiProperty({ example: 'Rabbit / Bunny' })
  @IsNotEmpty()
  @IsString()
  label!: string;

  @ApiPropertyOptional({ example: true, default: true })
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class PetSpeciesResponseDto {
  @ApiProperty() id!: string;
  @ApiProperty() name!: string;
  @ApiProperty() label!: string;
  @ApiProperty() isActive!: boolean;
  @ApiProperty() createdAt!: string;
  @ApiProperty() updatedAt!: string;
}
