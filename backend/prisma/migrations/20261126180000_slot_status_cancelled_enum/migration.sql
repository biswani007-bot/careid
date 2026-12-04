-- Additive enum extension for soft-cancelling manual/generated slots
ALTER TYPE "SlotStatus" ADD VALUE IF NOT EXISTS 'CANCELLED';
