import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/models.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.statusCode]);
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Thin REST client for the FastAPI backend. Holds the JWT in memory.
class ApiClient {
  ApiClient({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;
  String? token;

  /// Called when the server rejects the stored token (expired / account disabled).
  void Function()? onUnauthorized;

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = Uri.parse(AppConfig.apiBaseUrl);
    return base.replace(
      path: path,
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
  }

  String _detail(dynamic body, int code) {
    if (body is Map && body['detail'] != null) {
      final d = body['detail'];
      if (d is String) return d;
      if (d is List && d.isNotEmpty) {
        final f = d.first;
        if (f is Map && f['msg'] != null) return f['msg'].toString();
      }
    }
    return 'Something went wrong (error $code).';
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final req = http.Request(method, _uri(path, query));
    req.headers['Accept'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    try {
      final streamed = await _http.send(req).timeout(timeout);
      final res = await http.Response.fromStream(streamed);
      dynamic data;
      if (res.bodyBytes.isNotEmpty) {
        try {
          data = jsonDecode(utf8.decode(res.bodyBytes));
        } catch (_) {
          data = null;
        }
      }
      if (res.statusCode >= 200 && res.statusCode < 300) return data;
      if ((res.statusCode == 401 || res.statusCode == 403) && token != null) {
        // Only treat as a dead session when the account/token itself is rejected.
        final msg = _detail(data, res.statusCode);
        if (res.statusCode == 401 || msg.toLowerCase().contains('deactivated')) {
          onUnauthorized?.call();
        }
        throw ApiException(msg, res.statusCode);
      }
      throw ApiException(_detail(data, res.statusCode), res.statusCode);
    } on TimeoutException {
      throw ApiException('The server took too long to respond. Please try again.');
    } on SocketException {
      throw ApiException(
          'Cannot reach the server. Check your internet connection and the server address.');
    } on http.ClientException {
      throw ApiException(
          'Cannot reach the server. Check your internet connection and the server address.');
    }
  }

  List<T> _list<T>(dynamic data, T Function(Map<String, dynamic>) f) =>
      (data as List).map((e) => f(e as Map<String, dynamic>)).toList();

  // ---- public ----
  Future<Apartment> getApartment() async =>
      Apartment.fromJson(await _send('GET', '/api/apartment') as Map<String, dynamic>);

  Future<List<EmergencyContact>> emergencyContacts() async =>
      _list(await _send('GET', '/api/emergency-contacts'), EmergencyContact.fromJson);

  // ---- auth ----
  Future<({String token, AppUser user})> login(String email, String password) async {
    final j = await _send('POST', '/api/auth/login',
        body: {'email': email, 'password': password}) as Map<String, dynamic>;
    return (
      token: j['access_token'] as String,
      user: AppUser.fromJson(j['user'] as Map<String, dynamic>)
    );
  }

  Future<({String token, AppUser user})> register(Map<String, dynamic> body) async {
    final j = await _send('POST', '/api/auth/register', body: body) as Map<String, dynamic>;
    return (
      token: j['access_token'] as String,
      user: AppUser.fromJson(j['user'] as Map<String, dynamic>)
    );
  }

  Future<AppUser> me() async =>
      AppUser.fromJson(await _send('GET', '/api/auth/me') as Map<String, dynamic>);

  Future<AppUser> updateMe(Map<String, dynamic> body) async =>
      AppUser.fromJson(await _send('PUT', '/api/auth/me', body: body) as Map<String, dynamic>);

  // ---- assistant ----
  Future<ChatReply> chat(String message, String language) async => ChatReply.fromJson(
        await _send('POST', '/api/chat',
            body: {'message': message, 'language': language},
            timeout: const Duration(seconds: 50)) as Map<String, dynamic>,
      );

  Future<List<ChatHistoryItem>> chatHistory() async =>
      _list(await _send('GET', '/api/chat/history'), ChatHistoryItem.fromJson);

  // ---- providers ----
  Future<List<ServiceProviderInfo>> providers({String? category}) async => _list(
        await _send('GET', '/api/providers',
            query: category == null ? null : {'category': category}),
        ServiceProviderInfo.fromJson,
      );

  Future<ServiceProviderInfo> providerDetail(int providerId) async =>
      ServiceProviderInfo.fromJson(
          await _send('GET', '/api/providers/$providerId') as Map<String, dynamic>);

  Future<ServiceProviderInfo> updateProviderProfile(Map<String, dynamic> body) async =>
      ServiceProviderInfo.fromJson(
          await _send('PUT', '/api/provider/profile', body: body) as Map<String, dynamic>);

  Future<List<Slot>> providerSlots(int providerId) async =>
      _list(await _send('GET', '/api/providers/$providerId/slots'), Slot.fromJson);

  Future<ProviderMe> providerMe() async =>
      ProviderMe.fromJson(await _send('GET', '/api/provider/me') as Map<String, dynamic>);

  Future<void> setAvailability(bool value) async =>
      _send('PUT', '/api/provider/availability', body: {'is_available': value});

  Future<void> addSlot(DateTime start, DateTime end) async => _send('POST', '/api/provider/slots',
      body: {
        'start_time': start.toUtc().toIso8601String(),
        'end_time': end.toUtc().toIso8601String(),
      });

  Future<void> deleteSlot(int id) async => _send('DELETE', '/api/provider/slots/$id');

  // ---- bookings ----
  Future<List<Booking>> bookings() async =>
      _list(await _send('GET', '/api/bookings'), Booking.fromJson);

  Future<Booking> createBooking({
    required int providerId,
    required int slotId,
    required String description,
    int? complaintId,
  }) async =>
      Booking.fromJson(await _send('POST', '/api/bookings', body: {
        'provider_id': providerId,
        'slot_id': slotId,
        'description': description,
        if (complaintId != null) 'complaint_id': complaintId,
      }) as Map<String, dynamic>);

  Future<void> setBookingStatus(int id, String status) async =>
      _send('PATCH', '/api/bookings/$id/status', body: {'status': status});

  // ---- complaints ----
  Future<List<Complaint>> complaints() async =>
      _list(await _send('GET', '/api/complaints'), Complaint.fromJson);

  Future<Complaint> complaint(int id) async =>
      Complaint.fromJson(await _send('GET', '/api/complaints/$id') as Map<String, dynamic>);

  Future<ComplaintCreated> createComplaint({
    required String title,
    required String description,
    String? category,
  }) async =>
      ComplaintCreated.fromJson(await _send('POST', '/api/complaints', body: {
        'title': title,
        'description': description,
        if (category != null) 'category': category,
      }) as Map<String, dynamic>);

  Future<Complaint> updateComplaint(
    int id, {
    String? status,
    int? assignedProviderId,
    String? resolutionNotes,
  }) async =>
      Complaint.fromJson(await _send('PATCH', '/api/complaints/$id', body: {
        if (status != null) 'status': status,
        if (assignedProviderId != null) 'assigned_provider_id': assignedProviderId,
        if (resolutionNotes != null) 'resolution_notes': resolutionNotes,
      }) as Map<String, dynamic>);

  // ---- notifications ----
  Future<List<AppNotification>> notifications() async =>
      _list(await _send('GET', '/api/notifications'), AppNotification.fromJson);

  Future<int> unreadCount() async {
    final j = await _send('GET', '/api/notifications/unread-count') as Map<String, dynamic>;
    return (j['count'] as num).toInt();
  }

  Future<void> markRead(int id) async => _send('POST', '/api/notifications/$id/read');
  Future<void> markAllRead() async => _send('POST', '/api/notifications/read-all');

  // ---- admin ----
  Future<AdminStats> adminStats() async =>
      AdminStats.fromJson(await _send('GET', '/api/admin/stats') as Map<String, dynamic>);

  Future<List<AppUser>> adminUsers(String role) async =>
      _list(await _send('GET', '/api/admin/users', query: {'role': role}), AppUser.fromJson);

  Future<void> setUserActive(int id, bool active) async =>
      _send('PATCH', '/api/admin/users/$id', body: {'is_active': active});

  Future<Apartment> updateApartment(Map<String, dynamic> body) async =>
      Apartment.fromJson(await _send('PUT', '/api/admin/apartment', body: body) as Map<String, dynamic>);
}
