import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { DatabaseModule } from '@database/database.module';
import { NotificationsModule } from '@modules/notifications/notifications.module';
import { MessagingController } from './messaging.controller';
import { MessagingService } from './messaging.service';
import { MessagingRepository } from './messaging.repository';
import { ChatService } from './chat.service';
import { ChatGateway } from './chat.gateway';

@Module({
  imports: [DatabaseModule, NotificationsModule, JwtModule.register({})],
  controllers: [MessagingController],
  providers: [
    MessagingService,
    MessagingRepository,
    ChatService,
    ChatGateway,
  ],
  exports: [MessagingService, MessagingRepository, ChatService],
})
export class MessagingModule {}

