# Example Braiding Studio — KB Package

Sample knowledge base showing the format the agent reads. Every name, price,
address and number in this file is made up. Real salon knowledge bases are kept
out of this repository because they contain client business data.

Source priority: this package first. Do not invent prices or policies.

---

## 0. Agent Rules (must follow)

| Rule | Detail |
|---|---|
| Price source | Quote only styles listed in this KB. If missing or `UNKNOWN` → escalate to owner. |
| Do not invent | Never guess length/size surcharges beyond what is written here. |
| One location on cards | Ask which location is convenient. Confirmation must show **only one** address. |
| Languages | English, Spanish — reply in the language the customer writes in. |
| Booking status | Before deposit screenshot is verified: say **reserved / pending deposit**. After deposit verified: say **confirmed**. |
| Refunds | Owner only — escalate to a human. |

### Booking flow (collect in order)

1. Answer the question (price / hours / location / etc.)
2. Confirm style name (and price from this KB)
3. Ask preferred date and time
4. Ask which location (1 or 2)
5. Collect: full name, phone, email
6. Send reservation card with **one** location + deposit instructions
7. Wait for deposit screenshot → then mark confirmed

---

## 1. Business Basics

| Field | Value |
|---|---|
| Salon display name | Example Braiding Studio |
| Phone / Owner contact | 555-0100 |
| Languages | English, Spanish |
| Timezone | America/New_York |
| Opening hours | 9:00 AM – 7:00 PM |
| Walk-ins | Yes, before 5:00 PM |
| Location 1 | 100 Example Street, Springfield |
| Location 2 | 200 Sample Avenue, Springfield |

---

## 2. Services and Pricing

### Add-ons (not base style prices)

| Add-on | Price |
|---|---|
| Extra synthetic hair | +$15 |
| Wash | +$15 |

### Style Prices — Knotless

| Style / Service | Price | Hair | Notes |
|---|---|---|---|
| Small knotless, mid-back | $180 | Included | |
| Medium knotless, mid-back | $150 | Included | |

### Style Prices — Twists

| Style / Service | Price | Hair | Notes |
|---|---|---|---|
| Medium twists | $140 | Included | |

---

## 3. Booking and Payment

| Field | Value |
|---|---|
| Deposit | $25, non-refundable, deducted from the final price |
| Deposit method | Payment app; customer sends a screenshot |
| Hold | Reservation held for 2 hours while waiting for the deposit |
| Late arrival | 15 minutes grace, then the booking may be moved |

---

## 4. FAQ

| Question | Answer |
|---|---|
| Do you take walk-ins? | Yes, before 5:00 PM, depending on availability. |
| Can I bring my own hair? | Yes. |
| How long does it take? | Depends on the style; ask the stylist when booking. |

---

## 5. Escalate to Human

- Price for a style that is not listed
- Refunds, complaints, or anything about a past appointment
- Sensitive scalp or hair-health questions
