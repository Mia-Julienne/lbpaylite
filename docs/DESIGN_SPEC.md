# LBPay Lite design spec

Base frame 360x640 dp, Android, light theme only, Roboto. All sizes are dp. Layouts flex from 320 to 412 dp wide. Icons are Lucide outline icons, 24 dp unless stated.

## 0. Global rules
- Page background white. Top bar is fixed; content scrolls below it.
- Every tap target is at least 48x48 and has a Semantics label.
- Balance card amount uses dots as thousands separator ('44.000 XAF'). Amounts in lists use commas and a sign ('+5,000 XAF', '-2,500 XAF').
- Data screens have these states: ready; offline with saved data (ready layout plus amber Offline pill); offline with nothing saved (panel); empty (panel); error (panel).
- State panel = white, radius 16, padding 24 (20 on Balance empty/error), column gap 32, centred. Top group gap 16: a 64x64 badge (radius 20) holding a 32 icon in text colour, then title (32/40 bold, 28/36 when 'compact') and message (16/24 regular, centred). Under them a full-width text button (primary colour, bold 16, height 48). Badge colours: offline #EDF1F6 with WifiOff, empty #E6F3EB with Inbox, error #F9ECE9 with CircleAlert.

## 1. Home top bar
Height 72, white, horizontal padding 16, shadow 0/1 blur 2 rgba(1,127,63,0.15). Left: 'LB Pay Lite' 22/28 bold. Right: sync pill (radius 20, padding 9x6, gap 6, text 12/16 bold). Online: bg #EAF8EF, 8 dp primary dot, 'Synced just now' in emerald800. Offline: bg #FFF1CE, TriangleAlert 15 dp, 'Offline • Saved 10:15 AM' in #713C06. In empty and error states the pill is hidden.

## 2. Balance screen (home)
Body scrolls; padding 16 sides, 18 top and bottom, 20 between blocks.
- Block 1, balance card: height 132, radius 12, padding 16, gradient (about 168 degrees) from primary at 12% to #00CA65 at 100%. Content centred in a column. Row: ShieldCheck 16 white + 'Available balance' 12/16 white, gap 2. Below, amount 32/40 bold white with 20 top padding, e.g. '44.000 XAF'. Top-right corner, 8 from top and right: an eye button, padding 6, radius 12, bg #F6F8FB at 30% opacity, icon 20 white (Eye / EyeOff). Toggling masks the amount as '•••••• XAF' and is remembered.
- Block 2, actions row: two equal buttons, gap 16, each height 48, radius 8, padding 24x12, gap 10 between icon and label (16/24 bold). Left 'Send' outlined (white bg, 1 dp primary border, primary icon ArrowUpRight and label). Right 'Pay link' filled (primary bg, emerald50 icon QrCode and label).
- Block 3, recent payments: header row space-between: 'Recent payments' 18/26 bold; at right 'View all' 16/24 bold in accent (#D97706) with ArrowRight 24 in accent. Gap 12, then the 3 latest rows with gap 8.
- Transaction row: bg charcoal50 (#F6F8FB), radius 12, padding 16x8; inside, vertical padding 9, row space-between. Left column gap 2: counterparty 16/24 bold in text colour; time 12/16 regular in slate600. Right: amount. Incoming: 16/24 medium in emerald800. Outgoing: 16/24 bold in slate900.
- Interactions: Send switches to the Send tab; Pay link switches to the Receive tab (section 4); View all switches to the History tab; pull down to refresh runs sync. The bottom navigation replaces the former quick links row.
- Panels (top margin 68 under the bar): offline-nothing-saved: 'You’re offline' / 'Your last balance has been saved. Reconnect to check for updates.' / 'Try again'. Empty (padding 20): 'No balance yet' / 'Use a pay link to request your first payment.' / 'Open pay link'. Error (padding 20): 'Can’t load balance' / 'Try again to see your current balance.' / 'Try again'.

## 3. History screen
Detail top bar: height 72 (73 with a 1 dp slate300 bottom line when a panel shows, otherwise the same shadow as home), horizontal padding 16. On a pushed detail route, a 48x48 back button with ArrowLeft 22, gap 5, then the title 24/30 bold. On the History tab root, show the title without a back button.
- Filters row, top margin 12, padding 16x8, gap 8: three chips, height 36, FIXED widths 'All' 56, 'Money In' 106, 'Money Out' 112. Selected: bg primary, white 16/24 bold label, radius 20. Unselected: white bg, 1 dp slate300 border, radius 24, 16/24 medium label in text colour.
- Label 'Transactions' 14/20 medium slate600, padding 16x4, top margin 12.
- List: padding 16 sides, 6 top, gap 8, transaction rows as above, newest first, loaded 30 at a time. Money In = amount above zero; Money Out = below zero. Show MTN MoMo, Orange Money, or LBPay wallet on a row when its network is known. Include savings movements, penalties, and mobile-money transfers in the local transaction history.
- Panels (top margin 63): offline-nothing-saved 'You’re offline' / 'Reconnect to check your transaction history.' / 'Try again'. Empty 'No transactions yet' / 'Incoming and outgoing payments will appear here.' / 'Back to balance'. Error 'Can’t load history' / 'Try again to see your transactions.' / 'Try again'.

## 4. Pay Link screen
Detail top bar titled 'Pay Link', 1 dp slate300 bottom line, left padding 12. Body centred column, padding 16x13, gap 20.
- Intro: 'Receive money' 20/28 medium; under it 'Let your customer scan or open your link.' 14/20 regular slate600.
- QR card: width 256, 1 dp slate300 border, radius 14, padding 32, white. QR 200x200, black on white, real pay-link URL encoded.
- Link field (display only): full width, height 48, 1 dp #ACACAC border, radius 8, padding 24x12, gap 10; Link icon 24 in #747474; text 'lbpay.cm/@username' 16/24 medium #747474.
- Buttons, gap 12, full width: 'Copy link' filled with Copy icon; 'Share via WhatsApp / SMS' outlined with Share2 icon.
- Copy toast: positioned 82 from top, 20 from each side, height 48, radius 10, bg emerald50, padding 16; text '✓ Link copied!' 16/24 bold in emerald800; disappears after 2 seconds.
- Share sheet: see section 6.
- Panels (top margin 64): offline-nothing-saved compact 'You’re offline' / 'Reconnect to load your pay link and QR code.' / 'Try again'. Empty 'No pay link yet' / 'Create a link to share when you request a payment.' / 'Create pay link'. Error 'Can’t load pay link' / 'Try again before copying or sharing your link.' / 'Try again'.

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
Centred column, padding 24, gap 16. 64x64 badge radius 20 with a 32 icon: CircleCheck on #E6F3EB (success), Clock on #FFF1CE (pending), CircleAlert on #F9ECE9 (failed). Title 28/36 bold: 'Sent', 'Waiting for approval', 'Didn’t go through'. Message 16/24 centred. Reference text 12/16 slate600, selectable. Buttons: 'Done' filled; 'View in history' text.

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
On signed-in root screens, show a white bottom bar 68 dp high plus the system bottom inset, with top shadow offset 0/-1, blur 2, rgba(1,127,63,0.15). Use seven equal-width items in this order:

| Tab | Unselected Material icon | Selected Material icon | Visible label | Tooltip / full Semantics name |
| --- | --- | --- | --- | --- |
| Send | `arrow_circle_up_outlined` | `arrow_circle_up` | Send | Send |
| Receive | `arrow_circle_down_outlined` | `arrow_circle_down` | Receive | Receive |
| Save | `savings_outlined` | `savings` | Save | Save |
| Home | `home_outlined` | `home` | Home | Home |
| Add | `account_balance_wallet_outlined` | `account_balance_wallet` | Add | Add to wallet |
| History | `receipt_long_outlined` | `receipt_long` | History | History |
| Account | `person_outline` | `person` | Account | Account |

Use built-in Material icons at 26 dp. The Add icon has an 11 dp primary circle badge at its top right with a white 8 dp Add icon, in both states. Each tab is a centred column with a 56x32 dp icon pill (radius 16), a 2 dp gap, then its label. Show all seven labels all the time, on one line, at 12/14 medium. Unselected labels and icons are charcoal700; selected labels and icons are primary, with the selected label bold. Clamp only the bar labels' text scale to 1.0–1.15. Keep FittedBox scaleDown as a last resort and never wrap or clip the label. Each tab has at least a 48 dp tall tap target, a Tooltip with the full name, and Semantics with its full name, selected state, and position as 'Tab N of 7'.

The selected pill fades to emerald50; swap to the filled icon, scale it to 1.15, and lift it 2 dp. Animate over 180 ms with AnimatedScale and AnimatedContainer using Curves.easeOutBack. Keep a light haptic and Material ripple. Preserve visited tab state in an IndexedStack. The Android back button returns non-Home tabs to Home; on Home it exits. Home Send and Pay link actions switch tabs, and View all switches to History. The bar is hidden on login, register, lock, result, pot detail, and while a share sheet is open. The Add tab is titled 'Add to wallet' and has 'Add money' and 'Withdraw' chips below its top bar. The former Home quick links row is removed.

## Account screen
The Account tab has a top bar titled 'Account' with no back button. Content padding 16, gaps 16. The header card has charcoal50 background, radius 12, padding 16, a 56 dp primary circle with the person's initials in white 20/28 bold, the display name 18/26 bold, and '@handle' 14/20 slate600. The details card is white with a 1 dp slate300 border, radius 12. Each row has a 12/16 slate600 label above a 16/24 text value: Full name, Email, Phone number formatted '+237 6XX XXX XXX', Username ('@handle'), Member since, Verification level. Read details from the local profile table and refresh them from GET /v1/me on every sync. The security card shows a switch 'Unlock with fingerprint or face' only when strong biometrics are available; enabling it requires a biometric check first. It also has a 'Lock app now' row with a Lock icon. At the bottom show a full-width outlined 'Log out' button with LogOut icon, text, and border in #B42318. Its sheet title is 'Log out?', message is 'You will need internet to sign in again. Saved data on this phone will be removed.', and buttons are 'Log out' (filled #B42318, white label) and 'Cancel'. If unsent offline changes exist, replace the message with 'N changes have not been sent yet and will be lost.' Logging out clears the auth token, biometric setting, local PIN verifier, and all local database tables, then returns to login. The lock screen's 'Forgot PIN? Log out' action uses the same logout operation.
