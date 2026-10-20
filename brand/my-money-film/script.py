"""My Money explainer: scenes, on-screen text and narration (spoken with macOS `say`).

Each scene: (id, kicker, title, bullets, narration, shots). Shots are screen captures in ./shots, shown in
order inside a phone frame; the scene lasts as long as its narration plus a short breath.
"""

SCENES = [
    ("intro", "NEW IN JHAMGAT", "My Money",
     ["Your own cash, bank and wallets", "Private to you", "Connected to your group bills"],
     "Meet My Money, the new private money manager inside Jhamgat. "
     "Track your own cash, bank and wallets, right next to the bills you share with friends.",
     ["10_overview"]),

    ("why", "WHY", "One honest view of your money",
     ["Money is spread across cash, bank and wallets", "Paying for the group inflates your spending",
      "My Money keeps both clear"],
     "Your money is spread across cash, bank accounts and wallets. And when you pay a whole bill for friends, "
     "your spending looks higher than it really is. My Money keeps both clear.",
     ["08_dash_card"]),

    ("start", "STEP 1", "Start with your cash in hand",
     ["Dashboard, then tap My Money", "Only you can see it", "Type the cash you have right now"],
     "To start, open the Dashboard and tap My Money. Only you can see it. "
     "Begin with the cash in your pocket: just type how much you have right now.",
     ["02_intro", "04_cash_filled"]),

    ("bank", "STEP 2", "Add your bank or wallet",
     ["Nepali banks and wallets in a list", "Or type any name yourself", "Balance as of now: no double counting"],
     "Then add your bank or wallet. Pick it from the list of Nepali banks and wallets, "
     "or simply type any name yourself.",
     ["05_add_bank_prompt", "06_bank_dropdown", "07_bank_typed"]),

    ("overview", "OVERVIEW", "Everything at a glance",
     ["Money in all your accounts", "You owe · Coming back", "Needs attention · Budget left"],
     "The Overview shows the money in all your accounts, what you owe, what's coming back to you, "
     "anything that needs your attention, and how much of this month's budget is left. "
     "Tap the eye to hide amounts when others are around.",
     ["10_overview", "11_overview2"]),

    ("add", "EVERYDAY", "Add money in seconds",
     ["Expense, income or transfer", "Built-in calculator", "Pick the account, or create one right here",
      "Save & add another"],
     "Tap Add money to record spending, income or a transfer between your accounts. "
     "Use the built-in calculator, choose the account it was paid from, or create a new one right here, "
     "pick a category, and save.",
     ["50_add_calc", "51_picker", "13_new_cash_sheet"]),

    ("groups", "WITH YOUR GROUPS", "Group bills, counted once",
     ["Paid the bill? Choose your account", "Only your own share is spending", "Repayments aren't income"],
     "It works with your groups. When you pay a bill for friends, choose your account and it's recorded once. "
     "Only your own share counts as spending. When a friend pays you back, confirm it and pick where it arrived. "
     "A repayment is never counted as income.",
     ["20_bill_record", "21_bill_toast", "22_confirm_sheet", "23_confirm_toast"]),

    ("attention", "NOTHING GUESSED", "Needs attention",
     ["Record it in an account", "Match a record you entered", "Already in your opening balance"],
     "Skipped choosing an account? It waits in Needs attention. Record it, match a record you already entered, "
     "or mark it as already part of your opening balance. Nothing is ever guessed, and nothing is counted twice.",
     ["24_place"]),

    ("records", "NEPALI CALENDAR", "Records, day by day",
     ["Daily list with day totals", "Bikram Sambat calendar", "Month-by-month for the year"],
     "Records follows the Nepali calendar. See every day of Asoj or Kartik with daily totals, "
     "a calendar with income and spending on each date, and month by month bars for the whole year.",
     ["15_asoj_daily", "16_asoj_calendar", "16b_day_sheet", "17_monthly"]),

    ("stats", "STATS & BUDGETS", "Where your money goes",
     ["Spending by category", "Your group-bill shares included", "Monthly budgets with a 'today' line"],
     "Stats shows where your money goes, by category, with your share of group bills included. "
     "Set a monthly budget, overall or per category. The bar shows what you've spent, "
     "and the line marks today, so you can see if you're ahead of pace.",
     ["18_stats_asoj", "19_budget_asoj"]),

    ("accounts", "ACCOUNTS", "Every rupee explained",
     ["Cash, banks and wallets grouped", "Balance after every record", "Weekly balance check"],
     "Accounts groups your cash, banks and wallets, with the balance after every record. "
     "Once a week, compare with your real balance. If something is missing, add it, or save a labelled correction.",
     ["30_accounts", "31_account_detail", "40_check"]),

    ("loans", "PRIVATE LOANS", "Lent or borrowed",
     ["Track who owes whom", "Due dates on the Nepali calendar", "Nobody else is notified"],
     "Lent money to a friend, or borrowed from family? Track loans privately, with due dates on the Nepali "
     "calendar. Nobody else is ever notified.",
     ["60_loans", "61_loan", "62_owe"]),

    ("how", "UNDER THE HOOD", "Built to be trusted",
     ["Balances computed from an append-only journal", "Corrections keep history",
      "Safe against double taps and bad clocks", "Private, and covered by automated tests"],
     "Under the hood, every balance is calculated from an append-only journal of signed entries. "
     "Nothing is overwritten: corrections keep the history. Every save is protected against double taps, "
     "and money rules are covered by automated tests.",
     ["32_tx_detail"]),

    ("privacy", "YOUR DATA", "Yours to keep, or delete",
     ["Export to Excel (CSV)", "Turn off and delete any time", "Groups stay exactly as they are"],
     "Your data stays yours. Export everything to Excel, or turn My Money off and delete it at any time. "
     "Your groups stay exactly as they are.",
     ["70_settings"]),

    ("outro", "JHAMGAT 0.1.11", "My Money",
     ["Know what you have", "What you owe", "And what's coming back"],
     "My Money. Know what you have, what you owe, and what's coming back. Update Jhamgat today.",
     ["10_overview"]),
]
