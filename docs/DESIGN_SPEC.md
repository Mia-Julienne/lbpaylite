# LBPay Lite design spec

Base frame 360x640 dp, Android, light theme only, Roboto. All sizes are dp. Layouts flex from 320 to 412 dp wide. Icons are Lucide outline icons, 24 dp unless stated.

## 0. Global rules
- Page background white. Top bar is fixed; content scrolls below it.
- Every tap target is at least 48x48 and has a Semantics label.
- Balance card amount uses dots as thousands separator ('44.000 XAF'). Amounts in lists use commas and a sign ('+5,000 XAF', '-2,500 XAF').
- Data screens have these states: ready; offline with saved data (ready layout plus amber Offline pill); offline with nothing saved (panel); empty (panel); error (panel).
- State panel = white, radius 16, padding 24 (20 on Balance empty/error), column gap 32, centred. Top group gap 16: a 64x64 badge (radius 20) holding a 32 icon in text colour, then title (32/40 bold, 28/36 when 'compact') and message (16/24 regular, centred). Under them a full-width text button (primary colour, bold 16, height 48). Badge colours: offline #EDF1F6 with WifiOff, empty #E6F3EB with Inbox, error #F9ECE9 with CircleAlert.

## 1. Home top bar
Height 72, white, horizontal padding 16, shadow 0/1 blur 2 rgba(1,127,63,0.15). Left: 'LB Pay Lite' 22/28 bold. Right: sync pill (radius 20, padding 9x6, gap 6, text 12/16 bold). Online: bg #EAF8EF, 8 dp primary dot, 'Synced just now' in emerald800. Offline: bg #FFF1CE, TriangleAlert 15 dp, 'Offline â€¢ Saved 10:15 AM' in #713C06. In empty and error states the pill is hidden.

## 2. Balance screen (home)
Body scrolls; padding 16 sides, 18 top and bottom, 20 between blocks.
- Block 1, balance card: height 132, radius 12, padding 16, gradient (about 168 degrees) from primary at 12% to #00CA65 at 100%. Content centred in a column. Row: ShieldCheck 16 white + 'Available balance' 12/16 white, gap 2. Below, amount 32/40 bold white with 20 top padding, e.g. '44.000 XAF'. Top-right corner, 8 from top and right: an eye button, padding 6, radius 12, bg #F6F8FB at 30% opacity, icon 20 white (Eye / EyeOff). Toggling masks the amount as 'â€¢â€¢â€¢â€¢â€¢â€¢ XAF' and is remembered.
- Block 2, actions row: two equal buttons, gap 16, each height 48, radius 8, padding 24x12, gap 10 between icon and label (16/24 bold). Left 'Send' outlined (white bg, 1 dp primary border, primary icon ArrowUpRight and label). Right 'Pay link' filled (primary bg, emerald50 icon QrCode and label).
- Block 3, recent payments: header row space-between: 'Recent payments' 18/26 bold; at right 'View all' 16/24 bold in accent (#D97706) with ArrowRight 24 in accent. Gap 12, then the 3 latest rows with gap 8.
- Transaction row: bg charcoal50 (#F6F8FB), radius 12, padding 16x8; inside, vertical padding 9, row space-between. Left column gap 2: counterparty 16/24 bold in text colour; time 12/16 regular in slate600. Right: amount. Incoming: 16/24 medium in emerald800. Outgoing: 16/24 bold in slate900.
- Interactions: Send switches to the Send tab; Pay link switches to the Receive tab (section 4); View all switches to the History tab; pull down to refresh runs sync. The bottom navigation replaces the former quick links row.
- Panels (top margin 68 under the bar): offline-nothing-saved: 'Youâ€™re offline' / 'Your last balance has been saved. Reconnect to check for updates.' / 'Try again'. Empty (padding 20): 'No balance yet' / 'Use a pay link to request your first payment.' / 'Open pay link'. Error (padding 20): 'Canâ€™t load balance' / 'Try again to see your current balance.' / 'Try again'.

## 3. History screen
Detail top bar: height 72 (73 with a 1 dp slate300 bottom line when a panel shows, otherwise the same shadow as home), horizontal padding 16. On a pushed detail route, a 48x48 back button with ArrowLeft 22, gap 5, then the title 24/30 bold. On the History tab root, show the title without a back button.
- Filters row, top margin 12, padding 16x8, gap 8: three chips, height 36, FIXED widths 'All' 56, 'Money In' 106, 'Money Out' 112. Selected: bg primary, white 16/24 bold label, radius 20. Unselected: white bg, 1 dp slate300 border, radius 24, 16/24 medium label in text colour.
- Label 'Transactions' 14/20 medium slate600, padding 16x4, top margin 12.
- List: padding 16 sides, 6 top, gap 8, transaction rows as above, newest first, loaded 30 at a time. Money In = amount above zero; Money Out = below zero. Show MTN MoMo, Orange Money, or LBPay wallet on a row when its network is known. Include savings movements, penalties, and mobile-money transfers in the local transaction history.
- Panels (top margin 63): offline-nothing-saved 'Youâ€™re offline' / 'Reconnect to check your transaction history.' / 'Try again'. Empty 'No transactions yet' / 'Incoming and outgoing payments will appear here.' / 'Back to balance'. Error 'Canâ€™t load history' / 'Try again to see your transactions.' / 'Try again'.

## 4. Pay Link screen
Detail top bar titled 'Pay Link', 1 dp slate300 bottom line, left padding 12. Body centred column, padding 16x13, gap 20.
- Intro: 'Receive money' 20/28 medium; under it 'Let your customer scan or open your link.' 14/20 regular slate600.
- QR card: width 256, 1 dp slate300 border, radius 14, padding 32, white. QR 200x200, black on white, real pay-link URL encoded.
- Link field (display only): full width, height 48, 1 dp #ACACAC border, radius 8, padding 24x12, gap 10; Link icon 24 in #747474; text 'lbpay.cm/@username' 16/24 medium #747474.
- Buttons, gap 12, full width: 'Copy link' filled with Copy icon; 'Share via WhatsApp / SMS' outlined with Share2 icon.
- Copy toast: positioned 82 from top, 20 from each side, height 48, radius 10, bg emerald50, padding 16; text 'âœ“ Link copied!' 16/24 bold in emerald800; disappears after 2 seconds.
- Share sheet: see section 6.
- Panels (top margin 64): offline-nothing-saved compact 'Youâ€™re offline' / 'Reconnect to load your pay link and QR code.' / 'Try again'. Empty 'No pay link yet' / 'Create a link to share when you request a payment.' / 'Create pay link'. Error 'Canâ€™t load pay link' / 'Try again before copying or sharing your link.' / 'Try again'.

## 5. PIN sheet (bottom sheet)
Sheet: white, 24 top radius, padding 16, gap 12, scrim #111827 at 48%, 60x4 handle (#6A7B90) centred 5 from the top. Title 'Enter your 4-digit PIN' 20/28 bold. Subtitle 'Your PIN is only required when sending.' 12/16 in charcoal700. Four boxes 48x48, radius 10, 1 dp charcoal200 border, gap 12; a filled box shows a dash. The boxes' left and right edges align with the keypad. Shared keypad rows with 12 dp horizontal and vertical gaps: [1 2 3] [4 5 6] [7 8 9] [delete 0 submit]. All 12 keys have identical width and 56 dp height, radius 12. Digits are centred, 22/28 bold with tabular figures and no extra line-height padding. Number and delete keys use charcoal100; submit uses primary with an ArrowRight icon in emerald50, at 20% opacity until 4 digits are entered. Delete and arrow icons are 26 dp and centred. Pressing a key uses charcoal200 and light selection haptics. The shared keypad is used on the lock screen too.

## Lock screen
When a signed-in user with a PIN returns from the background or opens the app, show a full-screen white overlay and preserve the screen underneath. Respect safe areas. At the top show 'LB Pay Lite' 22/28 bold. Centre the title 'Enter your PIN' 20/28 bold and subtitle 'Unlock to continue' 12/16 charcoal700 above the four PIN boxes and shared keypad from section 5. If strong biometrics are enabled, show a text button below the keypad: Fingerprint icon and 'Use fingerprint / face' in primary, 16/24 bold. At the bottom show the text button 'Forgot PIN? Log out'. PIN entry is checked against the local salted verifier and follows the growing lockout countdown. Biometric unlock opens the app only; money actions continue to require server PIN verification.

## 6. Share sheet
Same sheet frame. Title 'Share pay link' 20/28 bold. Preview box: bg charcoal100, radius 12, padding 12, gap 4: 'Send me a payment:' 12/16 charcoal700, then the full URL 16/24 medium. Row of two equal buttons, gap 12: 'SMS' outlined, 'WhatsApp' filled.

## 7. Section reserved for the result screen (see 10)

## 8. Common form pieces (NEW)
- Text field: height 48, radius 8, 1 dp slate300 border (primary when focused), padding 16x12, text 16/24, label above 14/20 medium slate600, helper or error below 12/16 (error colour #B42318).
- Summary card: bg charcoal50, radius 12, padding 16, rows space-between 14/20, last row bold 16/24.
- Choice chips: same as History chips.

## 9. Send money (NEW)
Detail bar 'Send money'. Body padding 16, gap 16. 'Pay with' chips: 'My wallet' (default), 'MTN MoMo', 'Orange Money'; if a MoMo chip is chosen, show a field 'Your MoMo number'. Field 'To' (a phone number or @handle) with a line under it showing the detected receiver: 'LBPay wallet', 'MTN Mobile Money' or 'Orange Money'. Field 'Amount' with 'XAF' suffix (1,000 to 500,000). Summary card: Amount, Fee, Recipient gets, You pay in total. Fees: to an LBPay wallet free; wallet to MTN or Orange 2.5%; paying from MoMo straight to another MoMo number 3.5%. Filled button 'Review and send' (disabled until valid) opens the PIN sheet (only when paying from the wallet), then the Result screen.

## 10. Result screen (NEW)
Centred column, padding 24, gap 16. 64x64 badge radius 20 with a 32 icon: CircleCheck on #E6F3EB (success), Clock on #FFF1CE (pending), CircleAlert on #F9ECE9 (failed). Title 28/36 bold: 'Sent', 'Waiting for approval', 'Didnâ€™t go through'. Message 16/24 centred. Reference text 12/16 slate600, selectable. Buttons: 'Done' filled; 'View in history' text.

## 11. Add money (NEW)
Detail bar 'Add money'. Chips 'MTN MoMo' | 'Orange Money'. Fields 'Phone number' and 'Amount'. Summary card with the 1.6% fee. Filled 'Add money'. After tapping, a waiting panel: spinner (24, primary), title 'Approve on your phone', message 'Enter your MoMo PIN when the prompt appears. No prompt? Dial *126# (MTN) or #150*50# (Orange).', a 2-minute countdown, then 'Still waiting' and a text button 'Check status'. Success opens the Result screen.

## 12. Withdraw (NEW)
Detail bar 'Withdraw'. Chips 'MTN MoMo' | 'Orange Money'; fields 'Phone number', 'Amount' (minimum 1,000). Summary card with the 2.5% fee and 'You get'. Button 'Withdraw' opens the PIN sheet, then Result.

## 13. Savings list (NEW)
Detail bar 'Savings'. Pot cards in a list, gap 12, padding 16: card bg charcoal50, radius 12, padding 16, row gap 16. Left: progress ring 56 (primary arc on charcoal200) with the % in 12/16 bold. Middle column gap 2: pot name 16/24 bold; '47,500 of 75,000 XAF' 14/20 slate600; 'Next save: 2,500 XAF today' 12/16 slate600. Right: a streak chip (bg #FFF1CE, text #713C06, 12/16 bold) such as '19-day streak'. Bottom of screen: filled 'New pot' button, margin 16. Empty panel: 'No savings pots yet' / 'Pick a goal and save a little at a time.' / 'Create a pot'.

## 14. New pot (NEW)
Detail bar 'New pot'. Fields 'What are you saving for?' and 'Goal (XAF)'. Rhythm chips 'Daily' | 'Weekly' | 'Monthly'. Field 'Amount each time (XAF)' with a line 'You will reach your goal in about N days.' Slider 'If you skip, pay a penalty of' 1% to 25% (default 5%) with the cost per skip shown ('125 XAF'). Switch row 'Auto-save'. Filled 'Create pot'.

## 15. Pot detail (NEW)
Detail bar with the pot name. Ring 160 centred with the % (28/36 bold) and 'XAF 47,500 / 75,000' under it. Streak chip. Filled 'Save 2,500 now'. Switch row 'Auto-save'. Section 'History' with rows (deposit, missed, penalty). Footer text buttons: 'Collect' (enabled only at the goal) and 'Quit early' (error colour #B42318). 'Quit early' opens a sheet that shows the exact cost before confirming.

## Bottom navigation
On signed-in roots, show five equal width tabs: Send, Save, Home, History, Account. Home is the middle start tab and shows the wallet. The bar is 68 dp high plus the system bottom inset, with the existing top shadow. Each tab is a column with a 64x32 dp icon pill (radius 16), a 2 dp gap, and a visible one-line label. Every label stays visible when selected or unselected; use 12/14 medium charcoal700, selected primary and bold. Clamp only label scaling to 1.0–1.15 and use FittedBox scaleDown only as a last resort. The pill uses emerald50. Icons are Material outlined at 26 dp when unselected and filled at 26 dp when selected: Send arrow_circle_up_outlined/arrow_circle_up; Save savings_outlined/savings; Home home_outlined/home; History receipt_long_outlined/receipt_long; Account person_outline/person. Unselected icons are charcoal700; selected are primary. Selected icons scale to 1.15 and lift 2 dp. Animate over 180 ms with Curves.easeOutBack, keep the light haptic and ripple, and show a Tooltip on long press. Semantics gives each tab its selected state and 'Tab N of 5'. Keep visited tab state in IndexedStack. Android back returns to Home from any other tab and exits from Home. Detail screens push over the bar and hide it. Login and lock screens have no bar. Receive and Add are Home/menu destinations, not tabs.

## Account screen
The Account root has a top bar titled 'Account', no back button, and the shared menu button. Use 16 dp page padding and 24 dp section gaps. The profile card is charcoal50, radius 16, padding 20, with a 64 dp primary initials circle, display name, '@handle', and a Verified or Not verified chip. Grouped sections use uppercase 12/16 bold slate600 headings with 0.8 letter spacing. PROFILE lists full name, username, phone, email, and member since. VERIFICATION shows Level 0/1/2 and explains higher levels unlock higher daily limits. SECURITY shows biometric unlock only when supported, Lock app now, and Change PIN. HELP shows Contact support and About LBPay Lite. Log out is a full-width outlined formError action with the existing confirmation sheet and full local wipe. Do not show Delete account.

## Home (Wallet) update
Keep HomeTopBar with the sync pill and add its menu button after the pill. Under it show a local-time greeting with the first name (20/28 medium) and local saved time (12/16 slate600). Keep the existing gradient balance card and eye control, height 148. When pots have money, show the 'In savings pots: ... XAF' pill at the bottom. Replace the old Send/Pay link row with four equal 80 dp tiles (gap 12, radius 16, charcoal50): Add money, Send, Receive, Withdraw. Each has a 44 dp emerald50 icon circle with a 24 dp primary icon and a 12/16 medium label. Add money and Withdraw open Add or withdraw on the matching chip; Send selects the Send tab; Receive pushes Receive money. Below, show the savings nudge card with an accent bar, then Recent activity with See all and the latest five date-grouped records, then the centred 'Saved on this phone' footer. Activity rows use 40 dp type icons, counterparty, local time and network, signed amount, and Pending/Failed chips when relevant.

## Savings tab update
Show a top bar titled Savings with the shared menu button. The summary card is a 16 radius emerald800-to-emerald900 gradient with 20 dp padding, Total saved, three stats (Active pots, Saved this month, Best streak), dividers, and a full-width white New pot button. The YOUR POTS heading has a count chip. Pot cards are white, 1 dp slate300 border, radius 16, padding 16, with 60 dp progress ring, pot name, balance/goal, streak chip, divider, next-save line and Save now button, then rhythm, Auto-save, and skip-penalty chips. The HOW POTS WORK card shows Pick a rhythm, Save on time, Collect free at your goal. Empty state is 'No savings pots yet' / 'Pick a goal and save a little at a time.' / 'Create a pot'. Pot data stays locally visible while offline.

## Receive money update
Receive money is pushed from Home and has QR code, Pay link, Set amount chips. QR mode uses an emerald800-to-emerald900 gradient card, display name, optional verified icon, white QR square with 200 dp QR, @handle, and scan instruction; Copy pay link and Share sit below. Pay link mode shows the existing link field, Copy link, and share options. Set amount has Amount (XAF), optional Note, and Create request link; create an amount-specific local pay link and show the 'It will be ready when you are online.' message while offline. Under the tabs show WHO CAN PAY YOU with LBPay wallet, MTN/Orange, and shared-link methods, plus a ShieldCheck privacy note.

## Test mode and payment waiting
GET /v1/me returns mode 'sandbox' or 'live'. Only RAIL=campay with a non-demo Campay base URL is live. Show a Test mode chip in the menu when mode is sandbox; do not show an app-wide banner. Sandbox Add money waiting uses title 'Waiting for the test result' and explains that no real prompt or money movement occurs. Live waiting shows only the selected network's provider hint, or 'Check your phone for the approval prompt from [selected network] and enter your PIN to confirm.' Never hard-code USSD codes. Keep the two-minute countdown and Check status action.

## Top menu
Add a 24 dp menu icon in a 48x48 target at the right of Home and every tab root, with Semantics 'Open menu'. It opens a right side drawer, width min(320 dp, 85% of screen), white with 20 dp left corner radius and the standard scrim. The header has 56 dp initials, display name, @handle, verification chip, and Test mode chip in sandbox; tapping opens Account. Group rows are 52 dp high: MONEY (Add money, Withdraw, Receive money, Request an amount); SECURITY (Lock app now); HELP (Contact support, About LBPay Lite). Do not show Language or Basic view. The footer has the same outlined Log out action and the app version/build. Choosing a route closes the drawer and pushes the destination over the bar. Close the drawer before showing the lock overlay.
## Account screen
The Account tab has a top bar titled 'Account' with no back button. Content padding 16, gaps 16. The header card has charcoal50 background, radius 12, padding 16, a 56 dp primary circle with the person's initials in white 20/28 bold, the display name 18/26 bold, and '@handle' 14/20 slate600. The details card is white with a 1 dp slate300 border, radius 12. Each row has a 12/16 slate600 label above a 16/24 text value: Full name, Email, Phone number formatted '+237 6XX XXX XXX', Username ('@handle'), Member since, Verification level. Read details from the local profile table and refresh them from GET /v1/me on every sync. The security card shows a switch 'Unlock with fingerprint or face' only when strong biometrics are available; enabling it requires a biometric check first. It also has a 'Lock app now' row with a Lock icon. At the bottom show a full-width outlined 'Log out' button with LogOut icon, text, and border in #B42318. Its sheet title is 'Log out?', message is 'You will need internet to sign in again. Saved data on this phone will be removed.', and buttons are 'Log out' (filled #B42318, white label) and 'Cancel'. If unsent offline changes exist, replace the message with 'N changes have not been sent yet and will be lost.' Logging out clears the auth token, biometric setting, local PIN verifier, and all local database tables, then returns to login. The lock screen's 'Forgot PIN? Log out' action uses the same logout operation.

\n
## Splash screen
The native Android launch surface and the first Flutter screen are white and use the bundled LBPay wallet icon. Android 11 and earlier center the launcher icon. Android 12 and newer use a white system splash with the launcher icon as the animated icon. Flutter shows the wallet icon at 96 dp centered above a 24/30 bold Roboto wordmark rendered as text: 'LBPay' in text black, followed by 'Lite' in primary green. Do not use the wordmark image on the splash. Fade the Flutter content in over 300 ms. Keep it visible for at least 1500 ms while secure startup values are read and the local database opens lazily in the background. Do not wait for network access.

## First launch
After the splash, route using only secure local values. No account_seen marker and no token opens Register. An account_seen marker without a token opens Login. A saved pending signup opens email verification or PIN creation according to its local verification marker. A token without a local PIN verifier opens PIN setup. A token and local PIN verifier open the existing app behind its PIN lock (or the enabled biometric prompt). Write account_seen=true after successful signup or login and preserve it through logout; logout clears the token, local PIN verifier, onboarding scratch values, and local database. Disable Android app backup so the marker is removed on uninstall rather than restored.
