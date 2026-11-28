/// Example secrets file — copy to `secrets.dart` and fill in your Azure app
/// registration values. `secrets.dart` is gitignored.
///
/// See README.md → "Azure app registration" for click-by-click setup.
class Secrets {
  Secrets._();

  /// Azure app registration Application (client) ID.
  static const String azureClientId = 'YOUR_CLIENT_ID';

  /// Redirect URI registered in Azure: `msauth://<package>/<signature-hash>`
  /// Example: msauth://com.takatracker.app/Bk%2BC7p9...%3D
  static const String azureRedirectUri =
      'msauth://com.takatracker.app/YOUR_SIGNATURE_HASH';

  /// Personal Microsoft accounts only.
  static const String azureAuthority =
      'https://login.microsoftonline.com/consumers';

  /// Scopes requested from Microsoft Graph. AppFolder scope gives the app
  /// its own isolated folder (OneDrive/Apps/TakaTracker/) — never touches
  /// the user's other files.
  static const List<String> azureScopes = [
    'Files.ReadWrite.AppFolder',
    'offline_access',
    'User.Read',
    'openid',
    'profile',
  ];
}
