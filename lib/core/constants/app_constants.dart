class AppConstants {
  static const String appName = 'Spitizen';
  static const String version = '1.0.0';
  static const String buildNumber = '1';

  /// Configure at build time via --dart-define=SPITIZEN_API_URL=https://your-backend.example.com
  static const String defaultBackendUrl = String.fromEnvironment(
    'SPITIZEN_API_URL',
    defaultValue: 'http://node1.nitrobd.cloud:6449',
  );

  // Public non-secret Lavalink node metadata (credentials live strictly server-side)
  static const String defaultLavalinkIdentifier = 'Node 1';
  static const String defaultLavalinkHost = 'ms1.nexiohost.in';
  static const int defaultLavalinkPort = 8024;
  static const String defaultLavalinkLocation = 'US';
  static const String defaultLavalinkProvider = 'AIMBOT';

  static const int maxRecentlyPlayed = 50;
  static const int maxRecentSearches = 15;
  static const double desktopBreakpoint = 840.0;
}
