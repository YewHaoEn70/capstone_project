# Receipt Bookkeeper

Receipt Bookkeeper is a Flutter mobile app for Malaysian university students who manage an allowance, pay bills, and make day-to-day purchases in ringgit. It connects three questions students face: what they spent, what they still owe, and how much they can afford to spend next.

## How students use it

| Screen | What it does |
| --- | --- |
| Add | Scan a receipt or bill from the camera or gallery, review the extracted details, and assign an expense category. Students can also enter purchases, income, and recurring payments manually. |
| Records | Browse transactions by date, edit entries, and record full or partial bill payments from cash or bank. Each bill shows the amount outstanding. |
| Plan | Check a purchase paid in full or by instalments. The affordability check considers cash and bank balances, unpaid bills, upcoming payments, and the buffer the student wants to keep. |
| Budget | Set expected monthly income and a savings goal, review category limits alongside spending, and switch between daily, monthly, and yearly views. |
| Reports | Review cash inflows and outflows or open a trial balance to inspect account balances and movements for a selected period. |

For example, a student can photograph a water bill, confirm the amount due, and record a partial bank payment. The app tracks the remaining payable. When the student settles it later, the payment reduces the bank balance and the amount owed without counting the same expense twice.

## Technical implementation

- **Mobile app:** Flutter and Dart provide the Android interface, transaction review forms, calendar navigation, and financial calculations.
- **Receipt and bill processing:** On-device optical character recognition (OCR) extracts text from an image. A Dart parser maps the text into editable fields such as vendor, date, line items, and total before the student confirms the record.
- **Accounting:** The app builds balanced debit and credit entries for confirmed transactions. Monetary calculations use integer sen, and the same transaction data supports the cash-flow and trial balance reports.
- **Backend:** Supabase Auth handles sign-in. PostgreSQL stores transactions and line items, and a database function saves each transaction and its journal entries together.

## Résumé bullets

- Built a Flutter and Supabase personal finance app for Malaysian university students to capture receipts, track bills, and check purchase affordability.
- Developed an on-device OCR workflow and Dart parser that turn receipt and bill images into editable expense records with item-level categorisation.
- Implemented double-entry accounting for cash, bank, and payable transactions, including partial bill settlements, cash-flow reporting, and trial balance reporting.
