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

  /// Normalized MESH role strictly within {'student', 'parent'}.
  String get normalizedRole {
    final lower = role.trim().toLowerCase();
    if (lower == 'parent') return 'parent';
    return 'student';
  }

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

  Map<String, dynamic>? get jwtClaims {
    if (isDemo || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      if (map is Map) {
        return Map<String, dynamic>.from(map);
      }
    } catch (_) {}
    return null;
  }

  DateTime? get jwtExpiry {
    final claims = jwtClaims;
    if (claims != null && claims['exp'] is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        (claims['exp'] as num).toInt() * 1000,
      );
    }
    return null;
  }

  DateTime? get savedAtDateTime =>
      savedAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(savedAtMs) : null;

  bool get isExpired {
    final exp = jwtExpiry;
    if (exp == null) return false;
    return DateTime.now().isAfter(exp);
  }

  /// Never include token contents in `toString()` to avoid accidental log leakage.
  @override
  String toString() =>
      'AuthSession(role: $normalizedRole, isDemo: $isDemo, authenticated: $isAuthenticated)';

  Map<String, dynamic> toJson() => {
        'token': token,
        'cookieHeader': cookieHeader,
        'role': normalizedRole,
        'roleId': roleId,
        'profileId': profileId,
        'studentId': studentId,
        'personGuid': personGuid,
        'savedAtMs': savedAtMs,
        'isDemo': isDemo,
      };

  factory AuthSession.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AuthSession(token: '');
    final rawRole = json['role']?.toString().trim().toLowerCase() ?? 'student';
    final cleanRole = rawRole == 'parent' ? 'parent' : 'student';
    return AuthSession(
      token: json['token']?.toString() ?? '',
      cookieHeader: json['cookieHeader']?.toString() ?? '',
      role: cleanRole,
      roleId: json['roleId']?.toString() ?? '',
      profileId: (json['profileId'] as num?)?.toInt() ?? 0,
      studentId: (json['studentId'] as num?)?.toInt() ?? 0,
      personGuid: json['personGuid']?.toString() ?? '',
      savedAtMs: (json['savedAtMs'] as num?)?.toInt() ?? 0,
      isDemo: json['isDemo'] == true,
    );
  }

  static String _safeDecode(String s) {
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return s;
    }
  }

  static final RegExp _uuidRe = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  /// Parses raw `name=value; ...` cookie strings collected from MESH domains.
  /// Matches extension v2.2.0 priority (`aupd_token` first) and safely handles
  /// numeric `aupd_current_role` values (such as `4:1` or `2:1`).
  static AuthSession? parseFromCookies(Map<String, String> cookiesByUrl) {
    final schoolKv = <String, String>{};
    final otherKv = <String, String>{};

    cookiesByUrl.forEach((url, raw) {
      if (raw.trim().isEmpty) return;
      final isSchool = url.contains('school.mos.ru') ||
          url.contains('dnevnik.mos.ru') ||
          url.contains('uchebnik.mos.ru');
      final bucket = isSchool ? schoolKv : otherKv;
      for (final part in raw.split(';')) {
        final idx = part.indexOf('=');
        if (idx <= 0) continue;
        final name = part.substring(0, idx).trim();
        final value = part.substring(idx + 1).trim();
        if (name.isEmpty || value.isEmpty) continue;
        bucket[name] = value;
      }
    });

    final kv = <String, String>{...otherKv, ...schoolKv};

    String pickCookie(List<String> keys) {
      for (final key in keys) {
        final direct = schoolKv[key] ?? kv[key];
        if (direct == null) continue;
        final cleaned = _safeDecode(direct).replaceAll('"', '').trim();
        if (cleaned.length >= 20 && cleaned != 'null' && cleaned != 'undefined') {
          return cleaned;
        }
      }
      return '';
    }

    // Strict priority: aupd_token > auth_token > Auth-Token
    final token = pickCookie(const ['aupd_token', 'auth_token', 'Auth-Token', 'authToken']);
    if (token.isEmpty) return null;

    var role = 'student';
    var roleId = '';
    final rawRoleCookie = _safeDecode(kv['aupd_current_role'] ?? '').trim();
    if (rawRoleCookie.isNotEmpty) {
      final pieces = rawRoleCookie.split(':');
      final first = pieces[0].trim().toLowerCase();
      if (first == 'student' || first == 'parent') {
        role = first;
      } else if (first == '2') {
        // In MESH AUPD numeric roles: 1 = student, 2 = parent
        role = 'parent';
      } else if (first == '1') {
        role = 'student';
      }
      if (pieces.length > 1 && pieces[1].trim().isNotEmpty) {
        roleId = pieces[1].trim();
      } else if (RegExp(r'^\d+$').hasMatch(first)) {
        roleId = rawRoleCookie;
      }
    }

    final profileTypeCookie =
        _safeDecode(kv['profile_type'] ?? kv['aupd_profile_type'] ?? '')
            .trim()
            .toLowerCase();
    if (profileTypeCookie == 'student' || profileTypeCookie == 'parent') {
      role = profileTypeCookie;
    }

    final profileId = int.tryParse(_safeDecode(kv['profile_id'] ?? '').trim()) ??
        int.tryParse(_safeDecode(kv['aupd_profile_id'] ?? '').trim()) ??
        int.tryParse(_safeDecode(kv['student_id'] ?? '').trim()) ??
        0;

    final studentId = int.tryParse(_safeDecode(kv['student_id'] ?? '').trim()) ?? 0;

    var personGuid = '';
    for (final gKey in const ['person_id', 'contingent_guid', 'mesh_id']) {
      final candidate = _safeDecode(kv[gKey] ?? '').replaceAll('"', '').trim();
      if (_uuidRe.hasMatch(candidate)) {
        personGuid = candidate;
        break;
      }
    }

    // Filter out analytics/tracker cookies and CRLF characters; keep only MESH auth/session cookies.
    final headerSource = schoolKv.isNotEmpty ? schoolKv : kv;
    const trackerPrefixes = [
      '_ym_',
      '_ga',
      '_gid',
      'tmr_',
      'sputnik_',
      'top100',
      'adrum',
    ];
    final safeCookieName = RegExp(r'^[A-Za-z0-9_.-]{1,64}$');
    final filteredCookies = headerSource.entries.where((e) {
      final k = e.key.trim();
      final lower = k.toLowerCase();
      if (!safeCookieName.hasMatch(k)) return false;
      if (trackerPrefixes.any((p) => lower.startsWith(p))) return false;
      if (e.value.contains('\r') || e.value.contains('\n')) return false;
      return true;
    });
    final cookieHeader =
        filteredCookies.map((e) => '${e.key}=${e.value}').join('; ');

    final draft = AuthSession(
      token: token,
      cookieHeader: cookieHeader,
      role: role,
      roleId: roleId,
      profileId: profileId,
      studentId: studentId,
      personGuid: personGuid,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    // Also inspect JWT payload for person_id / mesh_id fallback
    if (draft.personGuid.isEmpty) {
      final claims = draft.jwtClaims;
      if (claims != null) {
        for (final key in const ['mesh_id', 'person_id', 'contingent_guid']) {
          final val = claims[key]?.toString().trim() ?? '';
          if (_uuidRe.hasMatch(val)) {
            return draft.copyWith(personGuid: val);
          }
        }
      }
    }

    return draft;
  }
}
