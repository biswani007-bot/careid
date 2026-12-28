import { Injectable } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { DatabaseService } from '@database/database.service';
import {
  ISupportRepository,
  TicketFilterOptions,
} from '../../domain/repositories/support.repository.interface';
import { SupportTicket, TicketReply } from '../../domain/entities/support.entity';

@Injectable()
export class SupportRepository implements ISupportRepository {
  constructor(private readonly db: DatabaseService) {}

  private mapReply(r: any): TicketReply {
    return {
      id: r.id,
      ticketId: r.ticketId,
      userId: r.userId,
      userRole: r.userRole || undefined,
      message: r.message,
      createdAt: r.createdAt instanceof Date ? r.createdAt : new Date(r.createdAt),
    };
  }

  private mapTicket(t: any): SupportTicket {
    return {
      id: t.id,
      ticketNumber: t.ticketNumber,
      userId: t.userId,
      userEmail: t.userEmail || undefined,
      userName: t.userName || undefined,
      subject: t.subject,
      description: t.description,
      category: t.category,
      priority: t.priority,
      status: (t.status || 'OPEN') as SupportTicket['status'],
      assignedTo: t.assignedTo ?? null,
      replies: Array.isArray(t.replies) ? t.replies.map((r: any) => this.mapReply(r)) : [],
      createdAt: t.createdAt instanceof Date ? t.createdAt : new Date(t.createdAt),
      updatedAt: t.updatedAt instanceof Date ? t.updatedAt : new Date(t.updatedAt),
    };
  }

  async createTicket(
    data: Omit<SupportTicket, 'id' | 'ticketNumber' | 'createdAt' | 'updatedAt' | 'replies'>,
  ): Promise<SupportTicket> {
    const year = new Date().getFullYear();
    const count = await this.db.supportTicket.count();
    const suffix = String(count + 1).padStart(5, '0');
    const rand = randomUUID().slice(0, 4).toUpperCase();
    const ticketNumber = `TKT-${year}-${suffix}-${rand}`;

    const created = await this.db.supportTicket.create({
      data: {
        ticketNumber,
        userId: data.userId,
        userEmail: data.userEmail || null,
        userName: data.userName || null,
        subject: data.subject,
        description: data.description,
        category: data.category || 'GENERAL',
        priority: data.priority || 'MEDIUM',
        status: data.status || 'OPEN',
        assignedTo: data.assignedTo || null,
      },
      include: { replies: { orderBy: { createdAt: 'asc' } } },
    });
    return this.mapTicket(created);
  }

  async findTickets(
    filters: TicketFilterOptions,
  ): Promise<{ data: SupportTicket[]; total: number; page: number; limit: number }> {
    const page = Math.max(1, Number(filters.page) || 1);
    const limit = Math.min(100, Math.max(1, Number(filters.limit) || 20));
    const skip = (page - 1) * limit;

    const where: any = {};
    if (filters.userId) where.userId = filters.userId;
    if (filters.status) where.status = filters.status.toUpperCase();
    if (filters.priority) where.priority = filters.priority.toUpperCase();
    if (filters.category) where.category = filters.category.toUpperCase();
    if (filters.search?.trim()) {
      const q = filters.search.trim();
      where.OR = [
        { ticketNumber: { contains: q, mode: 'insensitive' } },
        { subject: { contains: q, mode: 'insensitive' } },
        { description: { contains: q, mode: 'insensitive' } },
      ];
    }

    const [total, rows] = await Promise.all([
      this.db.supportTicket.count({ where }),
      this.db.supportTicket.findMany({
        where,
        skip,
        take: limit,
        orderBy: { createdAt: 'desc' },
        include: { replies: { orderBy: { createdAt: 'asc' } } },
      }),
    ]);

    return {
      data: rows.map((r: any) => this.mapTicket(r)),
      total,
      page,
      limit,
    };
  }

  async findTicketById(id: string): Promise<SupportTicket | null> {
    const row = await this.db.supportTicket.findUnique({
      where: { id },
      include: { replies: { orderBy: { createdAt: 'asc' } } },
    });
    return row ? this.mapTicket(row) : null;
  }

  async updateTicket(id: string, updates: Partial<SupportTicket>): Promise<SupportTicket | null> {
    const existing = await this.db.supportTicket.findUnique({ where: { id }, select: { id: true } });
    if (!existing) return null;

    const data: Record<string, any> = {};
    if (updates.status !== undefined) data.status = updates.status;
    if (updates.priority !== undefined) data.priority = updates.priority;
    if (updates.category !== undefined) data.category = updates.category;
    if (updates.assignedTo !== undefined) data.assignedTo = updates.assignedTo;
    if (updates.subject !== undefined) data.subject = updates.subject;
    if (updates.description !== undefined) data.description = updates.description;

    const updated = await this.db.supportTicket.update({
      where: { id },
      data,
      include: { replies: { orderBy: { createdAt: 'asc' } } },
    });
    return this.mapTicket(updated);
  }

  async addReply(
    ticketId: string,
    reply: Omit<TicketReply, 'id' | 'createdAt'>,
  ): Promise<TicketReply | null> {
    const existing = await this.db.supportTicket.findUnique({ where: { id: ticketId }, select: { id: true } });
    if (!existing) return null;

    const [created] = await this.db.$transaction([
      this.db.supportTicketReply.create({
        data: {
          ticketId,
          userId: reply.userId,
          userRole: reply.userRole || null,
          message: reply.message,
        },
      }),
      this.db.supportTicket.update({
        where: { id: ticketId },
        data: { updatedAt: new Date() },
      }),
    ]);

    return this.mapReply(created);
  }

  async getReplies(ticketId: string): Promise<TicketReply[]> {
    const rows = await this.db.supportTicketReply.findMany({
      where: { ticketId },
      orderBy: { createdAt: 'asc' },
    });
    return rows.map((r: any) => this.mapReply(r));
  }
}
