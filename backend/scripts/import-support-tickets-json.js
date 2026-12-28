/**
 * Idempotent JSON -> PostgreSQL importer for CareID Support Tickets & Replies.
 * Preserves original IDs, ticket numbers, statuses, timestamps, and replies.
 * Never deletes or overwrites data/support-tickets.json.
 */
const fs = require('fs');
const path = require('path');
const { Client } = require('pg');

async function main() {
  const jsonPath = process.argv[2] || path.resolve(process.cwd(), 'data', 'support-tickets.json');
  const dbUrl = process.env.DATABASE_URL;
  if (!dbUrl) {
    console.error('DATABASE_URL is required');
    process.exit(1);
  }

  if (!fs.existsSync(jsonPath)) {
    console.log(`JSON_FILE_NOT_FOUND: ${jsonPath} (0 tickets to import)`);
    return;
  }

  const raw = fs.readFileSync(jsonPath, 'utf-8').trim();
  const tickets = raw ? JSON.parse(raw) : [];
  if (!Array.isArray(tickets)) {
    throw new Error('support-tickets.json must contain a JSON array');
  }

  const client = new Client({ connectionString: dbUrl });
  await client.connect();

  let ticketsImported = 0;
  let ticketsSkipped = 0;
  let repliesImported = 0;
  let repliesSkipped = 0;

  try {
    await client.query('BEGIN');
    for (const t of tickets) {
      const res = await client.query(
        `INSERT INTO support_tickets
          (id, ticket_number, user_id, user_email, user_name, subject, description, category, priority, status, assigned_to, created_at, updated_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
         ON CONFLICT (id) DO NOTHING`,
        [
          t.id,
          t.ticketNumber,
          t.userId,
          t.userEmail || null,
          t.userName || null,
          t.subject,
          t.description,
          t.category || 'GENERAL',
          t.priority || 'MEDIUM',
          t.status || 'OPEN',
          t.assignedTo || null,
          t.createdAt ? new Date(t.createdAt) : new Date(),
          t.updatedAt ? new Date(t.updatedAt) : new Date(),
        ],
      );
      if (res.rowCount > 0) ticketsImported++;
      else ticketsSkipped++;

      for (const r of Array.isArray(t.replies) ? t.replies : []) {
        const rRes = await client.query(
          `INSERT INTO support_ticket_replies
            (id, ticket_id, user_id, user_role, message, created_at)
           VALUES ($1,$2,$3,$4,$5,$6)
           ON CONFLICT (id) DO NOTHING`,
          [
            r.id,
            r.ticketId || t.id,
            r.userId,
            r.userRole || null,
            r.message,
            r.createdAt ? new Date(r.createdAt) : new Date(),
          ],
        );
        if (rRes.rowCount > 0) repliesImported++;
        else repliesSkipped++;
      }
    }
    await client.query('COMMIT');
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    await client.end();
  }

  console.log(JSON.stringify({
    jsonPath,
    sourceTickets: tickets.length,
    ticketsImported,
    ticketsSkipped,
    repliesImported,
    repliesSkipped,
  }, null, 2));
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
