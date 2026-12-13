# Rankzy: Pakistan's pay-to-rank leaderboard

*Bid high. Rank higher.* A public leaderboard where products and businesses pay in rupees to claim a rank, and anyone can outbid them. Inspired by outbid.lol, rebuilt for Pakistan:

- PKR pricing: listings start at Rs 1,000, taking #1 costs Rs 500 more than the current #1, raises charge only the difference
- Payments by Raast, JazzCash, Easypaisa or bank transfer, with admin verification (no merchant account needed to launch)
- "Today" board resets at midnight Pakistan time
- Content rules: no WhatsApp/Telegram/Discord links, no link shorteners, tracking parameters removed

Stack: Rails 8, PostgreSQL, Propshaft, plain CSS, about 40 lines of vanilla JS. No Node or build step.

## Run it locally

```bash
bundle install
bin/rails db:prepare     # creates boli_development and runs migrations
bin/rails db:seed        # optional demo listings (made-up names)
bin/rails server
```

- Site: http://localhost:3000
- Admin: http://localhost:3000/admin (dev login: `admin` / `password`)

Postgres connects to `localhost` with your OS user by default. Override it with `DB_HOST`, `DB_USERNAME` and `DB_PASSWORD`.

## Tests

```bash
bin/rails test                              # full suite (models + full claim → pay → approve → raise flow)
ruby test/models/bid_rules_test.rb          # pricing rules, no Rails needed
ruby test/models/url_normalizer_test.rb     # URL rules, no Rails needed
```

## How it works

| Step | What happens |
|---|---|
| 1. Claim | Visitor fills in name, URL, tagline, category, contact and bid → `Listing` (pending) + `Payment` (awaiting_payment) |
| 2. Pay | Payment page shows your Raast/JazzCash/Easypaisa/IBAN details and a private **manage link** |
| 3. Submit proof | Buyer enters method, transaction ID (TID) and payer name → `submitted` |
| 4. Approve | You check the TID in your wallet/bank app, then click Approve in `/admin` → listing goes live, total updated |
| 5. Raise | Owner opens the manage link, enters a new total, pays only the difference |

Ranking: highest confirmed total wins, and ties go to the older listing. All bidding rules are in `app/models/bid_rules.rb`. Change the constants there to change prices.

Owners have no accounts. Each listing has a secret manage link (`/manage/:token`), shown on the payment page and in admin.

## Configuration (environment variables)

See `.env.example`. In production you need:

- `DATABASE_URL`, `SECRET_KEY_BASE` (`bin/rails secret`)
- `ADMIN_PASSWORD` (admin is locked until this is set), optionally `ADMIN_USER`
- `PAY_ACCOUNT_TITLE` and at least one of `PAY_RAAST_ID`, `PAY_JAZZCASH_NUMBER`, `PAY_EASYPAISA_NUMBER`, `PAY_BANK_IBAN`
- Email: `RESEND_API_KEY`, `MAIL_FROM`, `MAIL_REPLY_TO`, `APP_HOST` (see "Emails" below)

## Emails

Sent through [Resend](https://resend.com) to the listing's contact email (the phone number is only stored):

| When | Email |
|---|---|
| Buyer enters their transaction ID | "We got your payment details" |
| Admin approves | "You're live at #N" / "Raise confirmed", with the private manage link |
| Admin rejects | "We couldn't confirm your payment", with the admin note as the reason |

Setup: create a Resend account, add your domain under Domains and put the DNS records it gives you
(SPF, DKIM, and add a DMARC record too) at your domain registrar. Once it shows Verified, create an API key and set
`RESEND_API_KEY`, `MAIL_FROM` (an address on that domain), `MAIL_REPLY_TO` and `APP_HOST`.

Without `RESEND_API_KEY` nothing is sent: in production emails are skipped, in development they're written to
`tmp/mails/`. Preview them at `/rails/mailers` in development. Emails are sent in the background, from the
controllers only, so `demo:load` and tests never email anyone.

## Adding a payment gateway later (Safepay, PayFast, JazzCash API)

Manual mode is built so a gateway plugs in without touching the ranking logic:

1. When a payment is created, redirect to the gateway's checkout instead of the manual instructions (`PaymentsController#show`). Store the gateway's order id in `payments.reference` and set `provider` to the gateway name.
2. Add a webhook controller. Verify the gateway's signature, find the payment, and call `payment.approve!`. That's the same method the admin button uses, and it's idempotent-safe (approving twice raises).
3. Keep manual mode as a fallback for people who prefer Raast.

Every local gateway needs an FBR NTN and a Pakistani business bank account before it gives you live keys.

## Test data

```bash
bin/rails demo:load               # 30 listings with bids over 60 days, plus 30 days of visitors
bin/rails demo:load COUNT=80      # more listings
bin/rails demo:load VISITS=0      # listings only, no visitors
bin/rails demo:clear              # lists the dummy data and what stays; deletes nothing
bin/rails demo:clear CONFIRM=1    # deletes the dummy data (demo:load and seeds), keeps real listings
```

On production `demo:load` refuses unless you add `DEMO_OK=1` (visitors would see the fake data). `demo:clear` works anywhere, since it only removes fake data, and it deletes nothing without `CONFIRM=1`.

## Deploying

The app is set up for Railway (see below). Anywhere else needs: Ruby 3.2+, Postgres, the env vars above,
`bin/rails db:prepare` before each release, and `bin/rails server -b 0.0.0.0` to start (it listens on `$PORT`).

Health check: `GET /up`.

## Before launch checklist

- [ ] Replace the template in `app/views/pages/terms.html.erb` with lawyer-reviewed terms
- [ ] Register the business (NTN) and use a business account for receiving payments; record income for tax
- [ ] Describe it publicly as **paid advertising placement**, not a contest or prize. Nobody wins money, which keeps it clearly away from gambling/lottery rules (confirm with your lawyer)
- [ ] Pick and register a domain (none is set in the layout yet)
- [ ] Set up a support email and put it in the FAQ

## Deploying on Railway

1. New project → Deploy from GitHub repo → pick this repo. Railway builds it automatically (no Dockerfile); `railway.json` sets the start command and health check.
2. In the project, add a **PostgreSQL** database (+ New → Database → PostgreSQL).
3. In the app service → Variables, add:
   - `DATABASE_URL` = `${{Postgres.DATABASE_URL}}` (a reference to the database above)
   - `SECRET_KEY_BASE` = output of `bin/rails secret`
   - `ADMIN_PASSWORD` = a strong password for `/admin`
   - the `PAY_*` values from `.env.example`
   - `RESEND_API_KEY`, `MAIL_FROM`, `MAIL_REPLY_TO`, `APP_HOST` for emails
4. Settings → Networking → Generate Domain. Health check path: `/up`.

Migrations run automatically before every deploy (`db:prepare`, set in `railway.json`).
