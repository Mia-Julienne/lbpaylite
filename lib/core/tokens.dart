import 'package:material_ui/material_ui.dart';

abstract final class AppTokens {
  static const background = Color(0xFFFFFFFF);
  static const text = Color(0xFF111827);
  static const primary = Color(0xFF007A3D);
  static const accent = Color(0xFFD97706);
  static const formError = Color(0xFFB42318);
  static const pendingBg = Color(0xFFFFF1CE);
  static const pendingIconBg = Color(0xFFFFF1CE);

  static const emerald50 = Color(0xFFEFFAF3);
  static const emerald800 = Color(0xFF006633);
  static const emerald900 = Color(0xFF00432A);
  static const balanceCardSavedOpacity = Color(0x29FFFFFF);
  static const cardRadiusLarge = 16.0;
  static const quickActionHeight = 80.0;
  static const quickActionCircle = 44.0;
  static const homeGreetingGap = 12.0;
  static const sectionGapLarge = 24.0;

  static const charcoal50 = Color(0xFFF6F8FB);
  static const charcoal100 = Color(0xFFE9EEF4);
  static const charcoal200 = Color(0xFFD1DBE6);
  static const charcoal500 = Color(0xFF6A7B90);
  static const charcoal700 = Color(0xFF38475D);

  static const surface500 = Color(0xFFACACAC);
  static const surface700 = Color(0xFF747474);

  static const slate300 = Color(0xFFCBD5E1);
  static const slate600 = Color(0xFF475569);
  static const slate900 = Color(0xFF0F172A);

  static const syncOnlineBg = Color(0xFFEAF8EF);
  static const syncOfflineBg = Color(0xFFFFF1CE);
  static const syncOfflineText = Color(0xFF713C06);
  static const scrim = Color(0x7A111827);

  static const panelOfflineBg = Color(0xFFEDF1F6);
  static const panelEmptyBg = Color(0xFFE6F3EB);
  static const panelErrorBg = Color(0xFFF9ECE9);
  static const topBarShadowColor = Color.fromRGBO(1, 127, 63, 0.15);
  static const topBarShadowOffset = Offset(0, 1);
  static const transparent = Color(0x00000000);
  static const buttonPressedHighlight = Color(0x80EFFAF3);
  static const balanceEyeBackground = Color.fromRGBO(246, 248, 251, 0.3);

  static const gap2 = 2.0;
  static const gap5 = 5.0;
  static const gap6 = 6.0;
  static const gap8 = 8.0;
  static const gap9 = 9.0;
  static const gap10 = 10.0;
  static const gap12 = 12.0;
  static const gap16 = 16.0;
  static const gap32 = 32.0;

  static const screenHorizontalPadding = 16.0;
  static const screenMaxWidth = 412.0;
  static const splashLogoSize = 96.0;
  static const splashFadeDuration = Duration(milliseconds: 300);
  static const balanceBodyVerticalPadding = 18.0;
  static const balanceBlockGap = 20.0;
  static const balanceCardHeight = 132.0;
  static const balanceCardHeightNew = 148.0;
  static const balanceCardRadius = 12.0;
  static const balanceCardPadding = 16.0;
  static const balanceCardLabelIconSize = 16.0;
  static const balanceCardLabelGap = 2.0;
  static const balanceAmountTopPadding = 20.0;
  static const balanceEyeInset = 8.0;
  static const balanceEyeTargetSize = 48.0;
  static const balanceEyeVisualSize = 32.0;
  static const balanceEyePadding = 6.0;
  static const balanceEyeRadius = 12.0;
  static const balanceEyeIconSize = 20.0;
  static const balanceActionGap = 16.0;
  static const quickLinkHeight = 48.0;
  static const quickLinkIconSize = 20.0;
  static const quickLinkGap = 6.0;
  static const recentHeaderGap = 12.0;
  static const recentRowsGap = 8.0;
  static const viewAllIconSize = 24.0;
  static const balancePanelTopMargin = 68.0;
  static const historyPanelTopMargin = 63.0;
  static const historyFiltersTopMargin = 12.0;
  static const historyFiltersHorizontalPadding = 16.0;
  static const historyFiltersVerticalPadding = 8.0;
  static const historyFilterGap = 8.0;
  static const historyFilterHeight = 36.0;
  static const historyFilterTapHeight = 48.0;
  static const historyFilterSelectedRadius = 20.0;
  static const historyFilterUnselectedRadius = 24.0;
  static const historyFilterAllWidth = 56.0;
  static const historyFilterMoneyInWidth = 106.0;
  static const historyFilterMoneyOutWidth = 112.0;
  static const historyLabelTopMargin = 12.0;
  static const historyLabelVerticalPadding = 4.0;
  static const historyListTopPadding = 6.0;
  static const historyListGap = 8.0;
  static const historyPageSize = 30;
  static const bottomNavigationHeight = 68.0;
  static const bottomNavigationMinTapWidth = 48.0;
  static const bottomNavigationPillWidth = 64.0;
  static const bottomNavigationPillHeight = 32.0;
  static const bottomNavigationPillRadius = 16.0;
  static const bottomNavigationIconSize = 26.0;
  static const bottomNavigationBadgeSize = 11.0;
  static const bottomNavigationBadgeIconSize = 8.0;
  static const bottomNavigationBadgeOffset = 1.0;
  static const bottomNavigationLabelLineHeight = 14.0;
  static const bottomNavigationLabelGap = 2.0;
  static const bottomNavigationMinTextScale = 1.0;
  static const bottomNavigationMaxTextScale = 1.15;
  static const bottomNavigationLabel = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 12,
    height: 14 / 12,
    fontWeight: FontWeight.w500,
  );
  static const bottomNavigationAnimation = Duration(milliseconds: 180);
  static const bottomNavigationSelectedScale = 1.15;
  static const bottomNavigationSelectedLift = 2.0;
  static const bottomNavigationShadowOffset = Offset(0, -1);

  static const payLinkBodyVerticalPadding = 13.0;
  static const payLinkBodyGap = 20.0;
  static const payLinkQrCardWidth = 256.0;
  static const payLinkQrCardHorizontalPadding = 27.0;
  static const payLinkQrCardVerticalPadding = 32.0;
  static const payLinkQrCardRadius = 14.0;
  static const payLinkQrSize = 200.0;
  static const payLinkBorderWidth = 1.0;
  static const payLinkFieldHeight = 48.0;
  static const payLinkFieldRadius = 8.0;
  static const payLinkFieldHorizontalPadding = 24.0;
  static const payLinkFieldVerticalPadding = 12.0;
  static const payLinkIconSize = 24.0;
  static const payLinkFieldGap = 10.0;
  static const payLinkButtonGap = 12.0;
  static const payLinkPanelTopMargin = 64.0;
  static const copyToastTop = 82.0;
  static const copyToastSide = 20.0;
  static const copyToastHeight = 48.0;
  static const copyToastRadius = 10.0;
  static const copyToastPadding = 16.0;
  static const copyToastDuration = Duration(seconds: 2);

  static const pinTitle = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.bold,
  );
  static const pinCellSize = 48.0;
  static const pinCellRadius = 10.0;
  static const pinCellBorderWidth = 1.0;
  static const pinCellGap = 12.0;
  static const pinKeyHeight = 56.0;
  static const pinKeyRadius = 12.0;
  static const pinKeypadGap = 12.0;
  static const pinDigit = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.bold,
  );
  static const pinKeyIconSize = 26.0;
  static const pinSubmitRadius = 12.0;
  static const pinSubmitOpacityDisabled = 0.2;
  static const pinLockoutTick = Duration(seconds: 1);
  static const pinBiometricFailuresBeforeFallback = 3;
  static const pinFailuresBeforeLockout = 4;
  static const pinInitialLockout = Duration(seconds: 60);
  static const pinMaximumLockout = Duration(minutes: 15);
  static const pinHashIterations = 60000;

  static const sharePreviewRadius = 12.0;
  static const sharePreviewPadding = 12.0;
  static const sharePreviewGap = 4.0;

  static const formFieldHeight = 48.0;
  static const formFieldRadius = 8.0;
  static const formFieldBorderWidth = 1.0;
  static const formFieldHorizontalPadding = 16.0;
  static const formFieldVerticalPadding = 12.0;
  static const formLabelGap = 4.0;
  static const formHelperGap = 4.0;
  static const formBlockGap = 16.0;
  static const formChipGap = 8.0;
  static const formChipHeight = 36.0;
  static const formChipTapHeight = 48.0;
  static const formChipRadius = 24.0;
  static const formSelectedChipRadius = 20.0;
  static const summaryRadius = 12.0;
  static const summaryPadding = 16.0;
  static const summaryRowGap = 8.0;
  static const resultPadding = 24.0;
  static const resultGap = 16.0;
  static const resultBadgeSize = 64.0;
  static const resultBadgeRadius = 20.0;
  static const resultIconSize = 32.0;
  static const resultButtonGap = 8.0;
  static const waitingSpinnerSize = 24.0;
  static const waitingPanelRadius = 16.0;
  static const waitingPanelPadding = 20.0;
  static const waitingCountdownSeconds = 120;
  static const moneyPollInterval = Duration(seconds: 3);
  static const moneyPollDuration = Duration(minutes: 2);
  static const moneyCountdownTick = Duration(seconds: 1);
  static const recipientLookupDebounce = Duration(milliseconds: 300);
  static const potListGap = 12.0;
  static const potCardRadius = 12.0;
  static const potCardPadding = 16.0;
  static const potCardGap = 16.0;
  static const potListScreenPadding = 16.0;
  static const potListBottomButtonMargin = 16.0;
  static const potListRingSize = 56.0;
  static const potDetailRingSize = 160.0;
  static const potRingStrokeWidth = 5.0;
  static const potRingPercentSize = 12.0;
  static const potRingDetailPercentSize = 28.0;
  static const potEventRowPadding = 12.0;
  static const potEventRadius = 12.0;
  static const potEventGap = 8.0;
  static const potQuitSheetGap = 16.0;
  static const moneyMinimumXaf = 1000;
  static const moneyMaximumXaf = 500000;
  static const recentSyncWindow = Duration(minutes: 2);
  static const realtimeSyncInterval = Duration(seconds: 15);
  static const homeLogoWidth = 150.0;
  static const homeLogoHeight = 44.0;
  static const authLogoWidth = 260.0;
  static const authLogoHeight = 80.0;
  static const authWalletIconSize = 64.0;

  static const appButtonHeight = 48.0;
  static const appButtonRadius = 8.0;
  static const appButtonHorizontalPadding = 24.0;
  static const appButtonGap = 10.0;
  static const appButtonIconSize = 24.0;
  static const appButtonBorderWidth = 1.0;
  static const appButtonDisabledOpacity = 0.2;

  static const homeTopBarHeight = 72.0;
  static const detailTopBarHeight = 72.0;
  static const topBarHorizontalPadding = 16.0;
  static const payLinkTopBarLeftPadding = 12.0;
  static const topBarShadowBlur = 2.0;
  static const topBarDividerHeight = 1.0;
  static const syncPillRadius = 20.0;
  static const syncPillHorizontalPadding = 9.0;
  static const syncPillVerticalPadding = 6.0;
  static const syncDotSize = 8.0;
  static const syncAlertIconSize = 15.0;
  static const backTargetSize = 48.0;
  static const backIconSize = 22.0;

  static const transactionRadius = 12.0;
  static const transactionHorizontalPadding = 16.0;
  static const transactionVerticalPadding = 8.0;
  static const transactionInnerVerticalPadding = 9.0;
  static const accountCardRadius = 12.0;
  static const accountCardPadding = 16.0;
  static const accountAvatarSize = 56.0;
  static const accountAvatarText = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.bold,
  );
  static const accountNameText = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.bold,
  );
  static const accountDetailGap = 16.0;
  static const accountRowGap = 4.0;
  static const accountBorderWidth = 1.0;

  static const statePanelRadius = 16.0;
  static const statePanelPadding = 24.0;
  static const statePanelCompactPadding = 20.0;
  static const statePanelBadgeSize = 64.0;
  static const statePanelBadgeRadius = 20.0;
  static const statePanelIconSize = 32.0;
  static const statePanelMessageHorizontalPadding = 8.0;

  static const sheetTopRadius = 24.0;
  static const sheetHorizontalPadding = 16.0;
  static const sheetBottomPadding = 16.0;
  static const sheetHandleTop = 5.0;
  static const sheetHandleWidth = 60.0;
  static const sheetHandleHeight = 4.0;

  static const balanceCardGradient = LinearGradient(
    begin: Alignment(-0.12, -1),
    end: Alignment(0.12, 1),
    colors: [primary, Color(0xFF00CA65)],
    stops: [0.12, 1],
  );

  static const balance = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.bold,
  );
  static const t12 = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 12,
    height: 16 / 12,
  );
  static const t12bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.bold,
  );
  static const t14 = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 14,
    height: 20 / 14,
  );
  static const t14medium = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
  );
  static const body = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 16,
    height: 24 / 16,
  );
  static const t16medium = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w500,
  );
  static const action = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.bold,
  );
  static const t18bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.bold,
  );
  static const t20medium = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w500,
  );
  static const t20bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.bold,
  );
  static const t22bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.bold,
  );
  static const t24bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.bold,
  );
  static const t28bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 28,
    height: 36 / 28,
    fontWeight: FontWeight.bold,
  );
  static const t32bold = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.bold,
  );
}
