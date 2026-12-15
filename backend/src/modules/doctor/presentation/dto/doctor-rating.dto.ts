import { ApiProperty } from '@nestjs/swagger';
import { IsInt, Max, Min } from 'class-validator';
import { Type } from 'class-transformer';

export class SubmitDoctorRatingDto {
  @ApiProperty({ minimum: 1, maximum: 5, description: 'Star rating from 1 (Poor) to 5 (Excellent)' })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(5)
  rating!: number;
}

export class DoctorRatingSummaryDto {
  @ApiProperty() doctorProfileId!: string;
  @ApiProperty({ nullable: true }) averageRating!: number | null;
  @ApiProperty() totalRatings!: number;
  @ApiProperty({ nullable: true }) myRating!: number | null;
}
