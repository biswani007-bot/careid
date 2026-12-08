import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNotEmpty, IsString, IsOptional } from 'class-validator';

export class CreateConversationDto {
  @ApiProperty({ description: 'Target Patient Profile UUID (if doctor initiates) or Doctor Profile UUID (if patient initiates)' })
  @IsNotEmpty()
  @IsString()
  participantId!: string;

  @ApiPropertyOptional({ description: 'Associated Facility ID' })
  @IsOptional()
  @IsString()
  facilityId?: string;

  @ApiPropertyOptional({ description: 'Subject or consultation topic' })
  @IsOptional()
  @IsString()
  subject?: string;

  @ApiPropertyOptional({ description: 'Initial message body' })
  @IsOptional()
  @IsString()
  initialMessage?: string;

  @ApiPropertyOptional({ description: 'Optional client-generated idempotency key for initialMessage' })
  @IsOptional()
  @IsString()
  clientMessageId?: string;
}

export class SendMessageDto {
  @ApiProperty({ description: 'Direct message text content' })
  @IsNotEmpty()
  @IsString()
  content!: string;

  @ApiPropertyOptional({ description: 'Optional attachment UUID' })
  @IsOptional()
  @IsString()
  attachmentId?: string;

  @ApiPropertyOptional({ description: 'Optional client-generated idempotency key to prevent duplicate messages on retry' })
  @IsOptional()
  @IsString()
  clientMessageId?: string;
}

export class DirectMessageResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  conversationId!: string;

  @ApiProperty()
  senderUserId!: string;

  @ApiProperty()
  senderRole!: string;

  @ApiProperty()
  content!: string;

  @ApiPropertyOptional()
  attachmentId?: string;

  @ApiProperty()
  isRead!: boolean;

  @ApiPropertyOptional()
  readAt?: string;

  @ApiProperty()
  createdAt!: string;
}

export class ConversationResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  patientProfileId!: string;

  @ApiPropertyOptional()
  patientName?: string;

  @ApiProperty()
  doctorId!: string;

  @ApiPropertyOptional()
  doctorName?: string;

  @ApiPropertyOptional()
  facilityId?: string;

  @ApiPropertyOptional()
  subject?: string;

  @ApiProperty()
  lastMessageAt!: string;

  @ApiProperty()
  createdAt!: string;

  @ApiPropertyOptional({ type: DirectMessageResponseDto })
  lastMessage?: DirectMessageResponseDto;

  @ApiProperty({ default: 0 })
  unreadCount!: number;
}

export class ChatTemplateDto {
  @ApiProperty({ description: 'Template display title / category' })
  @IsNotEmpty()
  @IsString()
  title!: string;

  @ApiProperty({ description: 'Predefined response content' })
  @IsNotEmpty()
  @IsString()
  content!: string;
}

export class UpdateChatTemplateDto {
  @ApiPropertyOptional({ description: 'Updated template title' })
  @IsOptional()
  @IsString()
  title?: string;

  @ApiPropertyOptional({ description: 'Updated template content' })
  @IsOptional()
  @IsString()
  content?: string;
}

export class ChatTemplateResponseDto {
  @ApiProperty()
  id!: string;

  @ApiProperty()
  title!: string;

  @ApiProperty()
  content!: string;

  @ApiProperty()
  createdAt!: string;

  @ApiProperty()
  updatedAt!: string;
}

