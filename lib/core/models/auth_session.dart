import 'dart:convert';

class AuthSession {
  final String token;
  final String cookieHeader;
  final String role; // 'student' | 'parent'
  final String roleId;
  final int profileId;
  final int studentId;
  final String personGuid;
  final int savedAtMs;
  final bool isDemo;

  const AuthSession({
    required this.token,
    this.cookieHeader = '',
    this.role = 'student',
    this.roleId = '',
    this.profileId = 0,
    this.studentId = 0,
    this.personGuid = '',
    this.savedAtMs = 0,
    this.isDemo = false,
  });

  bool get isAuthenticated => isDemo || token.trim().isNotEmpty;

  AuthSession copyWith({
    String? token,
    String? cookieHeader,
    String? role,
    String? roleId,
    int? profileId,
    int? studentId,
    String? personGuid,
    int? savedAtMs,
    bool? isDemo,
  }) {
    return AuthSession(
      token: token ?? this.token,
      cookieHeader: cookieHeader ?? this.cookieHeader,
      role: role ?? this.role,
      roleId: roleId ?? this.roleId,
      profileId: profileId ?? this.profileId,
      studentId: studentId ?? this.studentId,
      personGuid: personGuid ?? this.personGuid,
      savedAtMs: savedAtMs ?? this.savedAtMs,
      isDemo: isDemo ?? this.isDemo,
    );
  }

  DateTime? get jwtExpiry {
    if (isDemo || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      if (map is Map && map['exp'] is num) {
        return DateTime.fromMillisecondsSinceEpoch((map['exp'] as num).toInt() * 1000);
      }
    } catch (_) {}
    return null;
  }

  bool get isExpired {
    final exp = jwtExpiry;
    if (exp == null) return false;
    return DateTime.now().isAfter(exp);
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'cookieHeader': cookieHeader,
        'role': role,
        'roleId': roleId,
        'profileId': profileId,
        'studentId': studentId,
        'personGuid': personGuid,
        'savedAtMs': savedAtMs,
        'isDemo': isDemo,
      };

  factory AuthSession.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AuthSession(token: '');
    return AuthSession(
      token: json['token']?.toString() ?? '',
      cookieHeader: json['cookieHeader']?.toString() ?? '',
      role: json['role']?.toString() ?? 'student',
      roleId: json['roleId']?.toString() ?? '',
      profileId: (json['profileId'] as num?)?.toInt() ?? 0,
      studentId: (json['studentId'] as num?)?.toInt() ?? 0,
      personGuid: json['personGuid']?.toString() ?? '',
      savedAtMs: (json['savedAtMs'] as num?)?.toInt() ?? 0,
      isDemo: json['isDemo'] == true,
    );
  }

  /// Parses raw `name=value; ...` cookie strings collected from one or more URLs.
  static AuthSession? parseFromCookies(Map<String, String> cookiesByUrl) {
    final kv = <String, String>{};
    for (final raw in cookiesByUrl.values) {
      if (raw.trim().isEmpty) continue;
      for (final part in raw.split(';')) {
        final idx = part.indexOf('=');
        if (idx <= 0) continue;
        final name = part.substring(0, idx).trim();
        final value = part.substring(idx + 1).trim();
        if (name.isEmpty || value.isEmpty) continue;
        kv[name] = value;
      }
    }

    String token = '';
    for (final key in const ['aupd_token', 'auth_token', 'mes_session', 'authToken']) {
      final candidate = kv[key]?.replaceAll('"', '').trim() ?? '';
      if (candidate.length >= 16) {
        token = candidate;
        break;
      }
    }
    if (token.isEmpty) return null;

    var role = 'student';
    var roleId = '';
    final currentRole = Uri.decodeComponent(kv['aupd_current_role'] ?? '');
    if (currentRole.contains(':')) {
      final pieces = currentRole.split(':');
      if (pieces[0].isNotEmpty) role = pieces[0];
      if (pieces.length > 1) roleId = pieces[1];
    } else if (currentRole == 'parent' || currentRole == 'student') {
      role = currentRole;
    }

    final profileId = int.tryParse(kv['profile_id'] ?? '') ??
        int.tryParse(kv['aupd_profile_id'] ?? '') ??
        0;

    final cookieHeader = kv.entries.map((e) => '${e.key}=${e.value}').join('; ');

    return AuthSession(
      token: token,
      cookieHeader: cookieHeader,
      role: role,
      roleId: roleId,
      profileId: profileId,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }
}
