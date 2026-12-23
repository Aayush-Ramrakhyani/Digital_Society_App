/*
 * api_service.dart
 *
 * Hardened HTTP client & session store for the FastAPI backend.
 * Features:
 *   - Configurable API base URL (--dart-define=API_BASE_URL or persisted override)
 *   - Persistent JWT + user session restoration via SharedPreferences
 *   - Request timeouts, unified ApiException mapping, and 401 session expiry hook
 *   - Injectable http.Client for deterministic offline unit/widget testing
 */

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isUnauthorized;
  final bool isNetworkError;

  const ApiException(
    this.message, {
    this.statusCode,
    this.isUnauthorized = false,
    this.isNetworkError = false,
  });

  @override
  String toString() => message;
}

class ApiService {
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );

  static const Duration requestTimeout = Duration(seconds: 12);
  static const String _tokenKey = 'griha_auth_token';
  static const String _userKey = 'griha_user_json';
  static const String _serverUrlKey = 'griha_server_url';

  static String _baseUrl = defaultBaseUrl;
  static String get baseUrl => _baseUrl;

  static http.Client _client = http.Client();
  static String? _authToken;
  static MemberCredential? _currentUser;

  static String? get authToken => _authToken;
  static MemberCredential? get currentUser => _currentUser;
  static bool lastNoticesFromCache = false;
  static bool lastContactsFromCache = false;

  /// Invoked when an authenticated request returns HTTP 401.
  static VoidCallback? onSessionExpired;

  static void setClientForTesting(http.Client client) {
    _client = client;
  }

  static void resetClient() {
    _client = http.Client();
  }

  static String friendlyError(Object error) {
    if (error is ApiException) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }

  static Future<void> setServerUrl(String rawUrl) async {
    final trimmed = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw const ApiException(
        'Enter a valid http:// or https:// server URL.',
      );
    }
    _baseUrl = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_serverUrlKey, trimmed);
    } catch (_) {}
  }

  static Future<void> resetServerUrl() async {
    _baseUrl = defaultBaseUrl;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_serverUrlKey);
    } catch (_) {}
  }

  /// Loads saved server URL & credentials and verifies the token against /me.
  static Future<MemberCredential?> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_serverUrlKey);
      if (savedUrl != null && savedUrl.isNotEmpty) {
        _baseUrl = savedUrl;
      }
      _authToken = prefs.getString(_tokenKey);
      final userRaw = prefs.getString(_userKey);
      if (_authToken == null || userRaw == null) {
        _authToken = null;
        _currentUser = null;
        return null;
      }
      _currentUser = MemberCredential.fromJson(
        jsonDecode(userRaw) as Map<String, dynamic>,
      );
    } catch (_) {
      return _currentUser;
    }

    // Re-validate token with backend if reachable; keep cached user on offline timeout.
    try {
      final res = await _client
          .get(Uri.parse('$_baseUrl/me'), headers: _headers())
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final refreshed = MemberCredential.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>,
        );
        await _persistSession(_authToken!, refreshed);
        return refreshed;
      }
      if (res.statusCode == 401) {
        await logout();
        return null;
      }
    } catch (_) {
      // Server offline; allow cached session to continue so user isn't locked out.
    }
    return _currentUser;
  }

  static Future<void> _persistSession(
    String token,
    MemberCredential user,
  ) async {
    _authToken = token;
    _currentUser = user;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
      await prefs.setString(_userKey, jsonEncode(user.toJson()));
    } catch (_) {}
  }

  static Future<void> logout() async {
    _authToken = null;
    _currentUser = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
    } catch (_) {}
  }

  static Map<String, String> _headers({bool jsonBody = false}) => {
        if (jsonBody) 'Content-Type': 'application/json',
        if (_authToken != null) 'Authorization': 'Bearer $_authToken',
      };

  static String _extractError(http.Response res, String fallback) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  static Future<http.Response> _send(
    Future<http.Response> Function() request, {
    bool isLoginRequest = false,
  }) async {
    try {
      final res = await request().timeout(requestTimeout);
      if (res.statusCode == 401 && !isLoginRequest && _authToken != null) {
        await logout();
        onSessionExpired?.call();
        throw const ApiException(
          'Session expired. Please sign in again.',
          statusCode: 401,
          isUnauthorized: true,
        );
      }
      return res;
    } on TimeoutException {
      throw const ApiException(
        'Request timed out. Check your connection and server URL.',
        isNetworkError: true,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('SocketException') ||
          msg.contains('ClientException') ||
          msg.contains('Connection refused') ||
          msg.contains('Failed host lookup')) {
        throw const ApiException(
          'Cannot reach server. Check your network or server URL.',
          isNetworkError: true,
        );
      }
      throw ApiException(msg.replaceFirst('Exception: ', ''));
    }
  }

  static Future<T> _get<T>(String path, T Function(dynamic) parser) async {
    final res = await _send(
      () => _client.get(Uri.parse('$_baseUrl$path'), headers: _headers()),
    );
    if (res.statusCode == 200) return parser(jsonDecode(res.body));
    throw ApiException(
      _extractError(res, 'GET $path failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool isLoginRequest = false,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$_baseUrl$path'),
        headers: _headers(jsonBody: true),
        body: jsonEncode(body),
      ),
      isLoginRequest: isLoginRequest,
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractError(res, 'POST $path failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  static Future<Map<String, dynamic>> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    final res = await _send(
      () => _client.put(
        Uri.parse('$_baseUrl$path'),
        headers: _headers(jsonBody: true),
        body: jsonEncode(body),
      ),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractError(res, 'PUT $path failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  static Future<void> _delete(String path) async {
    final res = await _send(
      () => _client.delete(Uri.parse('$_baseUrl$path'), headers: _headers()),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    throw ApiException(
      _extractError(res, 'DELETE $path failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  // ── Authentication ─────────────────────────────────────────────────────────

  static Future<MemberCredential> login(
    String houseno,
    String password,
  ) async {
    final data = await _post(
      '/login',
      {
        'houseno': houseno.trim().toUpperCase(),
        'password': password.trim(),
      },
      isLoginRequest: true,
    );
    final token = data['access_token'] as String? ?? '';
    final user = MemberCredential.fromJson(data['user'] as Map<String, dynamic>);
    await _persistSession(token, user);
    return user;
  }

  static Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    await _put('/auth/password', {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
    if (_currentUser != null && _authToken != null) {
      final updated = MemberCredential(
        houseno: _currentUser!.houseno,
        familyname: _currentUser!.familyname,
        role: _currentUser!.role,
        mustChangePassword: false,
        societyId: _currentUser!.societyId,
      );
      await _persistSession(_authToken!, updated);
    }
  }

  // ── Members ────────────────────────────────────────────────────────────────

  static Future<List<MemberCredential>> getMembers() => _get(
        '/members',
        (d) => (d as List).map((e) => MemberCredential.fromJson(e)).toList(),
      );

  static Future<List<MemberWithFamily>> getAllDetails() => _get(
        '/all_details',
        (d) => (d as List).map((e) => MemberWithFamily.fromJson(e)).toList(),
      );

  static Future<MemberWithFamily> getMemberDetails(String houseno) => _get(
        '/members/$houseno/details',
        (d) => MemberWithFamily.fromJson(d as Map<String, dynamic>),
      );

  static Future<void> addMember(Map<String, dynamic> data) =>
      _post('/members', data);

  static Future<void> updateMember(
    String houseno,
    Map<String, dynamic> data,
  ) =>
      _put('/members/$houseno', data);

  static Future<void> deleteMember(String houseno) =>
      _delete('/members/$houseno');

  static Future<void> addFamilyMember(Map<String, dynamic> data) =>
      _post('/family_members', data);

  static Future<void> updateFamilyMember(int id, Map<String, dynamic> data) =>
      _put('/family_members/$id', data);

  static Future<void> deleteFamilyMember(int id) =>
      _delete('/family_members/$id');

  // ── Notices (with offline cache fallback) ──────────────────────────────────

  static String _cacheKey(String suffix) =>
      'griha_cache_${suffix}_${_currentUser?.societyId ?? 'DEFAULT'}';

  static Future<void> _saveCache(String key, dynamic data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(data));
    } catch (_) {}
  }

  static Future<List<dynamic>?> _readCacheList(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw) as List<dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<List<Notice>> getNotices() async {
    try {
      final list = await _get('/notices', (d) => d as List<dynamic>);
      lastNoticesFromCache = false;
      await _saveCache(_cacheKey('notices'), list);
      return list.map((e) => Notice.fromJson(e)).toList();
    } on ApiException catch (e) {
      if (e.isNetworkError) {
        final cached = await _readCacheList(_cacheKey('notices'));
        if (cached != null) {
          lastNoticesFromCache = true;
          return cached.map((e) => Notice.fromJson(e)).toList();
        }
      }
      rethrow;
    }
  }

  static Future<void> addNotice(Map<String, dynamic> data) =>
      _post('/notices', data);

  static Future<void> updateNotice(int id, Map<String, dynamic> data) =>
      _put('/notices/$id', data);

  static Future<void> deleteNotice(int id) => _delete('/notices/$id');

  // ── Complaints & Photo Attachments ─────────────────────────────────────────

  static Future<List<Complaint>> getComplaints() => _get(
        '/complaints',
        (d) => (d as List).map((e) => Complaint.fromJson(e)).toList(),
      );

  static Future<List<Complaint>> getMemberComplaints(String houseno) => _get(
        '/complaints/$houseno',
        (d) => (d as List).map((e) => Complaint.fromJson(e)).toList(),
      );

  static Future<int?> addComplaint(Map<String, dynamic> data) async {
    final res = await _post('/complaints', data);
    return res['id'] as int?;
  }

  static Future<String> uploadComplaintPhoto(
    int complaintId,
    Uint8List bytes,
    String filename,
  ) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$_baseUrl/complaints/$complaintId/photo'),
    );
    if (_authToken != null) {
      req.headers['Authorization'] = 'Bearer $_authToken';
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    final streamed = await _client.send(req).timeout(requestTimeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return decoded['photo_url'] as String;
    }
    throw ApiException(
      _extractError(res, 'Photo upload failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  static Future<void> updateComplaint(int id, Map<String, dynamic> data) =>
      _put('/complaints/$id', data);

  // ── Maintenance ────────────────────────────────────────────────────────────

  static Future<List<Maintenance>> getMaintenance() => _get(
        '/maintenance',
        (d) => (d as List).map((e) => Maintenance.fromJson(e)).toList(),
      );

  static Future<List<Maintenance>> getMemberMaintenance(String houseno) => _get(
        '/maintenance/$houseno',
        (d) => (d as List).map((e) => Maintenance.fromJson(e)).toList(),
      );

  static Future<void> addMaintenance(Map<String, dynamic> data) =>
      _post('/maintenance', data);

  static Future<Map<String, dynamic>> addMaintenanceBulk(
    Map<String, dynamic> data,
  ) =>
      _post('/maintenance/bulk', data);

  static Future<void> updateMaintenance(int id, Map<String, dynamic> data) =>
      _put('/maintenance/$id', data);

  static Future<void> deleteMaintenance(int id) =>
      _delete('/maintenance/$id');

  static Future<void> submitMaintenancePayment(
    int id,
    String transactionId, {
    String? note,
  }) =>
      _post('/maintenance/$id/submit-payment', {
        'transaction_id': transactionId.trim(),
        'payment_note': note?.trim(),
      });

  static Future<String> exportMaintenanceCsv() async {
    final res = await _send(
      () => _client.get(
        Uri.parse('$_baseUrl/maintenance/export.csv'),
        headers: _headers(),
      ),
    );
    if (res.statusCode == 200) return res.body;
    throw ApiException(
      _extractError(res, 'Export failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  // ── Settings & Finance ─────────────────────────────────────────────────────

  static Future<SocietySettings> getSettings() => _get(
        '/settings',
        (d) => SocietySettings.fromJson(d as Map<String, dynamic>),
      );

  static Future<SocietySettings> updateSettings(Map<String, dynamic> data) =>
      _put('/settings', data).then(SocietySettings.fromJson);

  static Future<List<SocietyExpense>> getExpenses() => _get(
        '/expenses',
        (d) => (d as List).map((e) => SocietyExpense.fromJson(e)).toList(),
      );

  static Future<void> addExpense(Map<String, dynamic> data) =>
      _post('/expenses', data);

  static Future<void> deleteExpense(int id) => _delete('/expenses/$id');

  static Future<FinanceSummary> getFinanceSummary() => _get(
        '/finance/summary',
        (d) => FinanceSummary.fromJson(d as Map<String, dynamic>),
      );

  // ── Gate, Visitors, Vehicles & Emergency Directory ─────────────────────────

  static Future<List<UnitSummary>> getUnits() => _get(
        '/units',
        (d) => (d as List).map((e) => UnitSummary.fromJson(e)).toList(),
      );

  static Future<List<VisitorLog>> getVisitors({String? status}) {
    final query =
        (status != null && status.isNotEmpty) ? '?status=$status' : '';
    return _get(
      '/visitors$query',
      (d) => (d as List).map((e) => VisitorLog.fromJson(e)).toList(),
    );
  }

  static Future<VisitorLog> logVisitor(Map<String, dynamic> data) =>
      _post('/visitors', data).then(VisitorLog.fromJson);

  static Future<VisitorLog> inviteGuest(Map<String, dynamic> data) =>
      _post('/visitors/invite', data).then(VisitorLog.fromJson);

  static Future<VisitorLog> verifyGuestPass(String passCode) =>
      _post('/visitors/verify-pass', {'pass_code': passCode.trim()})
          .then(VisitorLog.fromJson);

  static Future<void> checkoutVisitor(int id) =>
      _put('/visitors/$id/checkout', {});

  static Future<List<VehicleRecord>> getVehicles({String? query}) {
    final q = (query != null && query.trim().isNotEmpty)
        ? '?q=${Uri.encodeQueryComponent(query.trim())}'
        : '';
    return _get(
      '/vehicles$q',
      (d) => (d as List).map((e) => VehicleRecord.fromJson(e)).toList(),
    );
  }

  static Future<void> addVehicle(Map<String, dynamic> data) =>
      _post('/vehicles', data);

  static Future<void> deleteVehicle(int id) => _delete('/vehicles/$id');

  static Future<List<EmergencyContact>> getContacts() async {
    try {
      final list = await _get('/contacts', (d) => d as List<dynamic>);
      lastContactsFromCache = false;
      await _saveCache(_cacheKey('contacts'), list);
      return list.map((e) => EmergencyContact.fromJson(e)).toList();
    } on ApiException catch (e) {
      if (e.isNetworkError) {
        final cached = await _readCacheList(_cacheKey('contacts'));
        if (cached != null) {
          lastContactsFromCache = true;
          return cached.map((e) => EmergencyContact.fromJson(e)).toList();
        }
      }
      rethrow;
    }
  }

  static Future<void> addContact(Map<String, dynamic> data) =>
      _post('/contacts', data);

  static Future<void> deleteContact(int id) => _delete('/contacts/$id');

  // ── Multi-Society, Polls, Amenities & Ops Backup ───────────────────────────

  static Future<List<SocietyInfo>> getSocieties() => _get(
        '/societies',
        (d) => (d as List).map((e) => SocietyInfo.fromJson(e)).toList(),
      );

  static Future<void> createSociety(Map<String, dynamic> data) =>
      _post('/societies', data);

  static Future<List<SocietyPoll>> getPolls() => _get(
        '/polls',
        (d) => (d as List).map((e) => SocietyPoll.fromJson(e)).toList(),
      );

  static Future<void> createPoll(Map<String, dynamic> data) =>
      _post('/polls', data);

  static Future<void> castVote(int pollId, int optionIndex) =>
      _post('/polls/$pollId/vote', {'option_index': optionIndex});

  static Future<void> closePoll(int pollId) => _put('/polls/$pollId/close', {});

  static Future<void> deletePoll(int pollId) => _delete('/polls/$pollId');

  static Future<List<Amenity>> getAmenities() => _get(
        '/amenities',
        (d) => (d as List).map((e) => Amenity.fromJson(e)).toList(),
      );

  static Future<void> createAmenity(Map<String, dynamic> data) =>
      _post('/amenities', data);

  static Future<List<AmenityBooking>> getBookings() => _get(
        '/bookings',
        (d) => (d as List).map((e) => AmenityBooking.fromJson(e)).toList(),
      );

  static Future<void> createBooking(Map<String, dynamic> data) =>
      _post('/bookings', data);

  static Future<void> cancelBooking(int bookingId) =>
      _delete('/bookings/$bookingId');

  static Future<Map<String, dynamic>> createBackup() =>
      _post('/admin/backup', {});

  // ── Daily Domestic Help / Staff Attendance & Ratings ──────────────────────

  static Future<List<DailyStaff>> getStaff({
    String? role,
    bool mineOnly = false,
  }) {
    final params = <String>[];
    if (role != null && role.isNotEmpty && role != 'All') {
      params.add('role=${Uri.encodeQueryComponent(role)}');
    }
    if (mineOnly) {
      params.add('mine_only=true');
    }
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    return _get(
      '/staff$query',
      (d) => (d as List).map((e) => DailyStaff.fromJson(e)).toList(),
    );
  }

  static Future<DailyStaff> addStaff(Map<String, dynamic> data) =>
      _post('/staff', data).then(DailyStaff.fromJson);

  static Future<void> deleteStaff(int staffId) => _delete('/staff/$staffId');

  static Future<void> assignStaffHouse(int staffId, {String? houseno}) =>
      _post('/staff/$staffId/assign', {
        if (houseno != null && houseno.trim().isNotEmpty)
          'houseno': houseno.trim().toUpperCase(),
      });

  static Future<void> unassignStaffHouse(int staffId, String houseno) =>
      _delete(
        '/staff/$staffId/assign/${Uri.encodeComponent(houseno.trim().toUpperCase())}',
      );

  static Future<DailyStaff> checkinStaff(int staffId) =>
      _post('/staff/$staffId/checkin', {}).then(DailyStaff.fromJson);

  static Future<DailyStaff> checkoutStaff(int staffId) =>
      _post('/staff/$staffId/checkout', {}).then(DailyStaff.fromJson);

  static Future<List<StaffAttendanceRecord>> getStaffAttendance(int staffId) =>
      _get(
        '/staff/$staffId/attendance',
        (d) => (d as List).map((e) => StaffAttendanceRecord.fromJson(e)).toList(),
      );

  static Future<DailyStaff> rateStaff(
    int staffId, {
    required int rating,
    String comment = '',
  }) =>
      _post('/staff/$staffId/review', {
        'rating': rating,
        'comment': comment.trim(),
      }).then(DailyStaff.fromJson);

  // ── Panic / Emergency SOS Alert Broadcast ──────────────────────────────────

  static Future<List<SosAlert>> getSosAlerts({String? status}) {
    final query = (status != null && status.isNotEmpty)
        ? '?status=${Uri.encodeQueryComponent(status)}'
        : '';
    return _get(
      '/sos$query',
      (d) => (d as List).map((e) => SosAlert.fromJson(e)).toList(),
    );
  }

  static Future<SosAlert> triggerSos({
    required String category,
    String note = '',
  }) =>
      _post('/sos', {
        'category': category.trim(),
        'note': note.trim(),
      }).then(SosAlert.fromJson);

  static Future<SosAlert> acknowledgeSos(int alertId) =>
      _put('/sos/$alertId/acknowledge', {}).then(SosAlert.fromJson);

  static Future<SosAlert> resolveSos(int alertId) =>
      _put('/sos/$alertId/resolve', {}).then(SosAlert.fromJson);

  // ── Society Document Vault / Bylaws Repository ─────────────────────────────

  static Future<List<SocietyDocument>> getDocuments({String? category}) {
    final query = (category != null && category.isNotEmpty && category != 'All')
        ? '?category=${Uri.encodeQueryComponent(category)}'
        : '';
    return _get(
      '/documents$query',
      (d) => (d as List).map((e) => SocietyDocument.fromJson(e)).toList(),
    );
  }

  static Future<SocietyDocument> uploadDocument({
    required String title,
    required String category,
    String description = '',
    required Uint8List bytes,
    required String filename,
  }) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$_baseUrl/documents'),
    );
    if (_authToken != null) {
      req.headers['Authorization'] = 'Bearer $_authToken';
    }
    req.fields['title'] = title.trim();
    req.fields['category'] = category.trim();
    req.fields['description'] = description.trim();
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    final streamed = await _client.send(req).timeout(requestTimeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return SocietyDocument.fromJson(decoded);
    }
    throw ApiException(
      _extractError(res, 'Document upload failed (${res.statusCode})'),
      statusCode: res.statusCode,
      isUnauthorized: res.statusCode == 401,
    );
  }

  static Future<void> deleteDocument(int docId) =>
      _delete('/documents/$docId');

  // ── Asset & AMC Renewal Tracker ────────────────────────────────────────────

  static Future<List<SocietyAsset>> getAssets({
    String? category,
    String? status,
  }) {
    final params = <String>[];
    if (category != null && category.isNotEmpty && category != 'All') {
      params.add('category=${Uri.encodeQueryComponent(category)}');
    }
    if (status != null && status.isNotEmpty) {
      params.add('status=${Uri.encodeQueryComponent(status)}');
    }
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    return _get(
      '/assets$query',
      (d) => (d as List).map((e) => SocietyAsset.fromJson(e)).toList(),
    );
  }

  static Future<SocietyAsset> addAsset(Map<String, dynamic> data) =>
      _post('/assets', data).then(SocietyAsset.fromJson);

  static Future<SocietyAsset> updateAsset(
    int assetId,
    Map<String, dynamic> data,
  ) =>
      _put('/assets/$assetId', data).then(SocietyAsset.fromJson);

  static Future<SocietyAsset> logAssetService(
    int assetId, {
    String? serviceDate,
    String? nextServiceOn,
    String notes = '',
  }) =>
      _post('/assets/$assetId/service', {
        if (serviceDate != null && serviceDate.trim().isNotEmpty)
          'service_date': serviceDate.trim(),
        if (nextServiceOn != null && nextServiceOn.trim().isNotEmpty)
          'next_service_on': nextServiceOn.trim(),
        'notes': notes.trim(),
      }).then(SocietyAsset.fromJson);

  static Future<void> deleteAsset(int assetId) => _delete('/assets/$assetId');

  // ── Late-Payment Penalties & Billing Rules ────────────────────────────────

  static Future<Map<String, dynamic>> applyLatePenalties({
    String? asOfDate,
  }) =>
      _post('/maintenance/apply-penalties', {
        if (asOfDate != null && asOfDate.trim().isNotEmpty)
          'as_of_date': asOfDate.trim(),
      });

  static Future<Map<String, dynamic>> waiveMaintenancePenalty(
    int maintenanceId,
  ) =>
      _post('/maintenance/$maintenanceId/waive-penalty', {});

  // ── Complaint SLA Escalation & Resident Ratings ────────────────────────────

  static Future<Complaint> escalateComplaint(
    int complaintId, {
    String note = '',
  }) =>
      _post('/complaints/$complaintId/escalate', {'note': note.trim()})
          .then(Complaint.fromJson);

  static Future<Complaint> rateComplaint(
    int complaintId, {
    required int rating,
    String review = '',
  }) =>
      _post('/complaints/$complaintId/rate', {
        'rating': rating,
        'review': review.trim(),
      }).then(Complaint.fromJson);

  // ── Resident Marketplace / Classifieds & Lost-and-Found ────────────────────

  static Future<List<MarketplacePost>> getMarketplacePosts({
    String? listingType,
    String? status,
  }) {
    final params = <String>[];
    if (listingType != null &&
        listingType.isNotEmpty &&
        listingType != 'All') {
      params.add('listing_type=${Uri.encodeQueryComponent(listingType)}');
    }
    if (status != null && status.isNotEmpty) {
      params.add('status=${Uri.encodeQueryComponent(status)}');
    }
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    return _get(
      '/marketplace$query',
      (d) => (d as List).map((e) => MarketplacePost.fromJson(e)).toList(),
    );
  }

  static Future<MarketplacePost> createMarketplacePost(
    Map<String, dynamic> data,
  ) =>
      _post('/marketplace', data).then(MarketplacePost.fromJson);

  static Future<MarketplacePost> updateMarketplaceStatus(
    int postId,
    String status,
  ) =>
      _put('/marketplace/$postId/status', {'status': status})
          .then(MarketplacePost.fromJson);

  static Future<void> deleteMarketplacePost(int postId) =>
      _delete('/marketplace/$postId');

  // ── Stats ──────────────────────────────────────────────────────────────────

  static Future<DashboardStats> getStats() => _get(
        '/stats',
        (d) => DashboardStats.fromJson(d as Map<String, dynamic>),
      );
}
