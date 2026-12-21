# Backups and server alerts

## Nightly backup (`.github/workflows/backup.yml`)

Every night at 00:30 UTC (02:30 in Jerusalem in winter) GitHub copies every row
of the real database: all `public` tables plus the sign-in accounts
(`auth.users`, `auth.identities`). The copy is packed, **encrypted with
`BACKUP_PASSWORD`**, and kept for 30 days under the workflow's runs
(Actions → Database backup → a run → Artifacts). Because the repository is
public, the file is useless without the password.

Not included: the table structure (it is in `supabase/migrations`) and uploaded
images (Supabase Storage).

### One-time setup

1. GitHub → the repository → Settings → Secrets and variables → Actions →
   New repository secret.
2. Name: `BACKUP_PASSWORD`, value: a long password you keep somewhere safe
   (a password manager or written down). **Without it no backup can be opened.**
3. Actions → Database backup → Run workflow, to make the first copy now.

### Restore

Download the `.enc` file from a run's Artifacts (it arrives zipped; unzip it), then:

```bash
BACKUP_PASSWORD=... SUPABASE_ACCESS_TOKEN=... SUPABASE_PROJECT=<project ref> \
  scripts/db_restore.sh wassilni-db-YYYYMMDD-HHMM.enc            # everything
  scripts/db_restore.sh wassilni-db-....enc public.orders public.order_items   # some tables
```

Rows that still exist are not touched; missing rows come back. Counters (order
numbers) continue after the highest restored value. For a brand-new Supabase
project, run "Connect real backend" first so the tables exist.

On a paid Supabase plan, Supabase also keeps its own daily backups (Dashboard →
Database → Backups); the workflow lists them at the end of each run.

## Hourly health check (`.github/workflows/health.yml`)

Every hour `scripts/health_check.sh` checks that:

- the Supabase project is running (`ACTIVE_HEALTHY`, not paused);
- the database answers;
- the automatic jobs (order dispatch, reminders) failed at most 5 times in the last hour;
- push notifications failed at most 5 times in the last hour.

It also reports orders stuck for more than 45 minutes (information only).

On a problem it waits a minute and checks again. If it is still failing it opens
the issue **«تنبيه: عطل بالسيرفر»** (or comments on the open one), so GitHub emails
the owner and shows it in the GitHub mobile app. When everything works again it
comments and closes the issue.
