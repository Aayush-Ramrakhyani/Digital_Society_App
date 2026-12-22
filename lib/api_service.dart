/*
 * api_service.dart
 *
 * Centralised HTTP client for the FastAPI backend.
 * Authenticates via POST /login, caches the Bearer JWT in memory, and
 * attaches Authorization headers across all subsequent requests.
 */

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'models.dart';

class ApiService {
  // Android emulator : http://10.0.2.2:8000
  // Flutter Web / physical device : http://localhost:8000  (or your PC's local IP)
  static const String baseUrl = 'http://localhost:8000';

  static String? _authToken;
  static String? get authToken => _authToken;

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

  static Future<T> _get<T>(String path, T Function(dynamic) parser) async {
    final res = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
    );
    if (res.statusCode == 200) return parser(jsonDecode(res.body));
    throw Exception(_extractError(res, 'GET $path failed (${res.statusCode})'));
  }

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final res = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers(jsonBody: true),
      body: jsonEncode(body),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'POST $path failed (${res.statusCode})'));
  }

  static Future<Map<String, dynamic>> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    final res = await http.put(
      Uri.parse('$baseUrl$path'),
      headers: _headers(jsonBody: true),
      body: jsonEncode(body),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'PUT $path failed (${res.statusCode})'));
  }

  static Future<void> _delete(String path) async {
    final res = await http.delete(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    throw Exception(
      _extractError(res, 'DELETE $path failed (${res.statusCode})'),
    );
  }

  // ── Authentication ─────────────────────────────────────────────────────────

  static Future<MemberCredential> login(
    String houseno,
    String password,
  ) async {
    final data = await _post('/login', {
      'houseno': houseno.trim().toUpperCase(),
      'password': password.trim(),
    });
    _authToken = data['access_token'] as String?;
    return MemberCredential.fromJson(data['user'] as Map<String, dynamic>);
  }

  static void logout() {
    _authToken = null;
  }

  static Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) =>
      _put('/auth/password', {
        'current_password': currentPassword,
        'new_password': newPassword,
      });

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

  // ── Notices ────────────────────────────────────────────────────────────────

  static Future<List<Notice>> getNotices() => _get(
        '/notices',
        (d) => (d as List).map((e) => Notice.fromJson(e)).toList(),
      );

  static Future<void> addNotice(Map<String, dynamic> data) =>
      _post('/notices', data);

  static Future<void> updateNotice(int id, Map<String, dynamic> data) =>
      _put('/notices/$id', data);

  static Future<void> deleteNotice(int id) => _delete('/notices/$id');

  // ── Complaints ─────────────────────────────────────────────────────────────

  static Future<List<Complaint>> getComplaints() => _get(
        '/complaints',
        (d) => (d as List).map((e) => Complaint.fromJson(e)).toList(),
      );

  static Future<List<Complaint>> getMemberComplaints(String houseno) => _get(
        '/complaints/$houseno',
        (d) => (d as List).map((e) => Complaint.fromJson(e)).toList(),
      );

  static Future<void> addComplaint(Map<String, dynamic> data) =>
      _post('/complaints', data);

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

  // ── Stats ──────────────────────────────────────────────────────────────────

  static Future<DashboardStats> getStats() => _get(
        '/stats',
        (d) => DashboardStats.fromJson(d as Map<String, dynamic>),
      );
}
