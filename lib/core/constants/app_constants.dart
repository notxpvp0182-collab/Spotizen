class AppConstants {
  static const String appName = 'Spotizen';
  static const String version = '2.1.0';
  static const String buildNumber = '4';
  static const String developerName = 'Ahmed';

  static const String defaultBackendUrl = String.fromEnvironment(
    'SPOTIZEN_API_URL',
    defaultValue: 'http://node1.nitrobd.cloud:6449',
  );

  // Optional public Discord Rich Presence App ID (NOT a bot)
  static const String discordAppId = String.fromEnvironment(
    'SPOTIZEN_DISCORD_APP_ID',
    defaultValue: '1558881271449391114',
  );

  static const String defaultLavalinkIdentifier = 'Node 1';
  static const String defaultLavalinkHost = 'ms1.nexiohost.in';
  static const int defaultLavalinkPort = 8024;
  static const String defaultLavalinkLocation = 'US';
  static const String defaultLavalinkProvider = 'AIMBOT';

  static const int maxRecentlyPlayed = 50;
  static const int maxRecentSearches = 15;
  static const double desktopBreakpoint = 840.0;
}
