import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digital_society/api_service.dart';
import 'package:digital_society/models.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiService.logout();
    await ApiService.resetServerUrl();
    ApiService.onSessionExpired = null;
    ApiService.resetClient();
  });

  test('login persists token and restoreSession validates via /me', () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/login' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'access_token': 'jwt-token-123',
              'token_type': 'bearer',
              'user': {
                'houseno': 'A101',
                'familyname': 'Sharma',
                'role': 'member',
                'must_change_password': false,
              },
            }),
            200,
          );
        }
        if (req.url.path == '/me' && req.method == 'GET') {
          expect(req.headers['Authorization'], 'Bearer jwt-token-123');
          return http.Response(
            jsonEncode({
              'houseno': 'A101',
              'familyname': 'Sharma Updated',
              'role': 'member',
              'must_change_password': false,
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final loggedIn = await ApiService.login('a101', 'pass123');
    expect(loggedIn.houseno, 'A101');
    expect(ApiService.authToken, 'jwt-token-123');

    final restored = await ApiService.restoreSession();
    expect(restored, isNotNull);
    expect(restored!.familyname, 'Sharma Updated');
  });

  test('401 on authenticated request clears session and calls onSessionExpired',
      () async {
    bool expiredTriggered = false;
    ApiService.onSessionExpired = () => expiredTriggered = true;

    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/login') {
          return http.Response(
            jsonEncode({
              'access_token': 'expired-token',
              'user': {
                'houseno': 'C001',
                'familyname': 'Chairman',
                'role': 'chairman',
                'must_change_password': true,
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({'detail': 'Session expired. Please sign in again.'}),
          401,
        );
      }),
    );

    await ApiService.login('C001', 'chairman123');
    expect(ApiService.authToken, 'expired-token');

    await expectLater(
      ApiService.getNotices(),
      throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'unauth', true)),
    );
    expect(expiredTriggered, isTrue);
    expect(ApiService.authToken, isNull);
  });

  test('setServerUrl validates scheme and strips trailing slash', () async {
    await expectLater(
      ApiService.setServerUrl('not-a-url'),
      throwsA(isA<ApiException>()),
    );

    await ApiService.setServerUrl('http://192.168.1.50:8000/');
    expect(ApiService.baseUrl, 'http://192.168.1.50:8000');
  });

  test('delete checks non-2xx error responses', () async {
    ApiService.setClientForTesting(
      MockClient(
        (_) async => http.Response(
          jsonEncode({'detail': 'Notice not found'}),
          404,
        ),
      ),
    );

    await expectLater(
      ApiService.deleteNotice(999),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', 'Notice not found'),
      ),
    );
  });

  test('settings, payment proof submission, finance summary and csv export work',
      () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/settings' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'society_name': 'Shanti Residency',
              'upi_id': 'shanti@okaxis',
              'bank_name': 'SBI',
              'account_number': '998877',
              'ifsc_code': 'SBIN0001',
              'default_monthly_fee': 2200,
            }),
            200,
          );
        }
        if (req.url.path == '/maintenance/5/submit-payment' &&
            req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['transaction_id'], 'UTR123456');
          return http.Response(
            jsonEncode({'response': 'payment submitted for verification'}),
            200,
          );
        }
        if (req.url.path == '/finance/summary' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'total_billed': 5000,
              'total_collected': 3000,
              'total_pending': 2000,
              'verifying_count': 1,
              'total_expenses': 1200,
              'net_balance': 1800,
              'expenses_by_category': [
                {'category': 'Security', 'total': 1200},
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/maintenance/export.csv' && req.method == 'GET') {
          return http.Response('ID,HouseNo,Amount\n1,A101,1500.00\n', 200);
        }
        return http.Response('Not found', 404);
      }),
    );

    final settings = await ApiService.getSettings();
    expect(settings.societyName, 'Shanti Residency');
    expect(settings.upiId, 'shanti@okaxis');
    expect(settings.defaultMonthlyFee, 2200);

    await ApiService.submitMaintenancePayment(5, 'UTR123456', note: 'GPay');

    final summary = await ApiService.getFinanceSummary();
    expect(summary.netBalance, 1800);
    expect(summary.verifyingCount, 1);
    expect(summary.expensesByCategory.first.category, 'Security');

    final csv = await ApiService.exportMaintenanceCsv();
    expect(csv, contains('A101'));
  });

  test('gate visitor OTP, vehicles search and emergency contacts work',
      () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/visitors/invite' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 1,
              'houseno': 'A101',
              'visitor_name': 'Karan',
              'phone': '999',
              'purpose': 'Guest',
              'vehicle_no': '',
              'pass_code': '482910',
              'status': 'Expected',
              'logged_by': 'Sharma',
            }),
            200,
          );
        }
        if (req.url.path == '/visitors/verify-pass' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 1,
              'houseno': 'A101',
              'visitor_name': 'Karan',
              'phone': '999',
              'purpose': 'Guest',
              'vehicle_no': '',
              'pass_code': '482910',
              'status': 'Inside',
              'entry_time': '2026-12-22 11:00',
              'logged_by': 'Guard',
            }),
            200,
          );
        }
        if (req.url.path == '/vehicles' && req.method == 'GET') {
          expect(req.url.queryParameters['q'], 'GJ01');
          return http.Response(
            jsonEncode([
              {
                'id': 7,
                'houseno': 'A101',
                'plate_no': 'GJ01AB1234',
                'vehicle_type': '4-Wheeler',
                'model': 'Swift',
                'parking_slot': 'P-04',
                'familyname': 'Sharma',
              }
            ]),
            200,
          );
        }
        if (req.url.path == '/contacts' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'Main Gate Security',
                'role_label': 'Security',
                'phone': '100',
                'available_hours': '24x7',
                'is_emergency': true,
              }
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final invite = await ApiService.inviteGuest({'visitor_name': 'Karan'});
    expect(invite.passCode, '482910');
    expect(invite.status, 'Expected');

    final verified = await ApiService.verifyGuestPass('482910');
    expect(verified.status, 'Inside');

    final vehicles = await ApiService.getVehicles(query: 'GJ01');
    expect(vehicles.single.plateNo, 'GJ01AB1234');
    expect(vehicles.single.parkingSlot, 'P-04');

    final contacts = await ApiService.getContacts();
    expect(contacts.single.isEmergency, isTrue);
  });

  test('offline notices cache fallback, polls, bookings, and photo upload work',
      () async {
    bool serverDown = false;
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (serverDown) {
          throw http.ClientException('Connection refused');
        }
        if (req.url.path == '/notices' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'head': 'Cached Notice',
                'content': 'Stored offline',
                'date': '2026-12-22',
                'issue_by': 'Secretary',
              }
            ]),
            200,
          );
        }
        if (req.url.path == '/complaints/3/photo' && req.method == 'POST') {
          return http.Response(
            jsonEncode({'photo_url': '/uploads/complaint_3_abc.png'}),
            200,
          );
        }
        if (req.url.path == '/polls' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 10,
                'question': 'Solar roof?',
                'options': ['Yes', 'No'],
                'counts': [4, 1],
                'total_votes': 5,
                'my_vote': 0,
                'closes_on': '',
                'created_by': 'Chairman',
                'created_at': '2026-12-22',
                'is_closed': false,
              }
            ]),
            200,
          );
        }
        if (req.url.path == '/amenities' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'Clubhouse Hall',
                'location': 'Wing A',
                'booking_note': '',
              }
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    // Fetch online -> caches notices
    final onlineNotices = await ApiService.getNotices();
    expect(onlineNotices.single.head, 'Cached Notice');
    expect(ApiService.lastNoticesFromCache, isFalse);

    // Simulate network outage -> serves cached notices
    serverDown = true;
    final offlineNotices = await ApiService.getNotices();
    expect(offlineNotices.single.head, 'Cached Notice');
    expect(ApiService.lastNoticesFromCache, isTrue);

    serverDown = false;
    final url = await ApiService.uploadComplaintPhoto(
      3,
      Uint8List.fromList([1, 2, 3, 4]),
      'leak.png',
    );
    expect(url, '/uploads/complaint_3_abc.png');

    final polls = await ApiService.getPolls();
    expect(polls.single.question, 'Solar roof?');
    expect(polls.single.myVote, 0);

    final amenities = await ApiService.getAmenities();
    expect(amenities.single.name, 'Clubhouse Hall');
  });

  test('daily staff attendance, check-in/out and resident ratings work',
      () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/staff' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'Sunita Devi',
                'role_type': 'Maid',
                'phone': '9876500001',
                'badge_code': 'DH-101',
                'is_inside': false,
                'last_checkin': null,
                'last_checkout': null,
                'assigned_houses': ['A101'],
                'avg_rating': 4.5,
                'review_count': 2,
                'my_rating': 5,
                'my_comment': 'Punctual',
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/staff/1/checkin' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 1,
              'name': 'Sunita Devi',
              'role_type': 'Maid',
              'phone': '9876500001',
              'badge_code': 'DH-101',
              'is_inside': true,
              'last_checkin': '2026-12-23 08:15',
              'last_checkout': null,
              'assigned_houses': ['A101'],
              'avg_rating': 4.5,
              'review_count': 2,
              'my_rating': 5,
              'my_comment': 'Punctual',
            }),
            200,
          );
        }
        if (req.url.path == '/staff/1/review' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['rating'], 5);
          return http.Response(
            jsonEncode({
              'id': 1,
              'name': 'Sunita Devi',
              'role_type': 'Maid',
              'phone': '9876500001',
              'badge_code': 'DH-101',
              'is_inside': true,
              'last_checkin': '2026-12-23 08:15',
              'last_checkout': null,
              'assigned_houses': ['A101'],
              'avg_rating': 4.7,
              'review_count': 3,
              'my_rating': 5,
              'my_comment': 'Very reliable',
            }),
            200,
          );
        }
        if (req.url.path == '/staff/1/attendance' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 9,
                'staff_id': 1,
                'checkin_time': '2026-12-23 08:15',
                'checkout_time': null,
                'logged_by': 'Guard',
              },
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final staff = await ApiService.getStaff();
    expect(staff.single.name, 'Sunita Devi');
    expect(staff.single.assignedHouses, ['A101']);
    expect(staff.single.avgRating, 4.5);

    final checkedIn = await ApiService.checkinStaff(1);
    expect(checkedIn.isInside, isTrue);

    final rated = await ApiService.rateStaff(
      1,
      rating: 5,
      comment: 'Very reliable',
    );
    expect(rated.avgRating, 4.7);
    expect(rated.reviewCount, 3);

    final logs = await ApiService.getStaffAttendance(1);
    expect(logs.single.loggedBy, 'Guard');
    expect(logs.single.checkoutTime, isNull);
  });

  test('emergency SOS trigger, acknowledge, resolve and listing work',
      () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/sos' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['category'], 'Medical');
          return http.Response(
            jsonEncode({
              'id': 11,
              'houseno': 'A101',
              'familyname': 'Sharma',
              'category': 'Medical',
              'note': 'Lobby help needed',
              'status': 'Active',
              'created_at': '2026-12-23 10:20',
            }),
            200,
          );
        }
        if (req.url.path == '/sos/11/acknowledge' && req.method == 'PUT') {
          return http.Response(
            jsonEncode({
              'id': 11,
              'houseno': 'A101',
              'familyname': 'Sharma',
              'category': 'Medical',
              'note': 'Lobby help needed',
              'status': 'Acknowledged',
              'created_at': '2026-12-23 10:20',
              'acknowledged_by': 'Main Gate Guard',
              'acknowledged_at': '2026-12-23 10:21',
            }),
            200,
          );
        }
        if (req.url.path == '/sos/11/resolve' && req.method == 'PUT') {
          return http.Response(
            jsonEncode({
              'id': 11,
              'houseno': 'A101',
              'familyname': 'Sharma',
              'category': 'Medical',
              'note': 'Lobby help needed',
              'status': 'Resolved',
              'created_at': '2026-12-23 10:20',
              'acknowledged_by': 'Main Gate Guard',
              'resolved_by': 'Patel',
            }),
            200,
          );
        }
        if (req.url.path == '/sos' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 11,
                'houseno': 'A101',
                'familyname': 'Sharma',
                'category': 'Medical',
                'note': 'Lobby help needed',
                'status': 'Active',
                'created_at': '2026-12-23 10:20',
              },
            ]),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final triggered = await ApiService.triggerSos(
      category: 'Medical',
      note: 'Lobby help needed',
    );
    expect(triggered.isActive, isTrue);
    expect(triggered.houseno, 'A101');

    final acked = await ApiService.acknowledgeSos(11);
    expect(acked.isAcknowledged, isTrue);
    expect(acked.acknowledgedBy, 'Main Gate Guard');

    final resolved = await ApiService.resolveSos(11);
    expect(resolved.status, 'Resolved');
    expect(resolved.resolvedBy, 'Patel');

    final alerts = await ApiService.getSosAlerts();
    expect(alerts.single.category, 'Medical');
  });

  test('document vault upload, category filter and deletion work', () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/documents' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 4,
              'title': 'Society Bylaws 2026',
              'category': 'Bylaws',
              'description': 'Cooperative bylaws',
              'file_name': 'bylaws.pdf',
              'file_url': '/uploads/doc_abc.pdf',
              'file_size': 1024,
              'uploaded_by': 'Secretary',
              'created_at': '2026-12-23',
            }),
            200,
          );
        }
        if (req.url.path == '/documents' && req.method == 'GET') {
          expect(req.url.queryParameters['category'], 'Bylaws');
          return http.Response(
            jsonEncode([
              {
                'id': 4,
                'title': 'Society Bylaws 2026',
                'category': 'Bylaws',
                'description': 'Cooperative bylaws',
                'file_name': 'bylaws.pdf',
                'file_url': '/uploads/doc_abc.pdf',
                'file_size': 1024,
                'uploaded_by': 'Secretary',
                'created_at': '2026-12-23',
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/documents/4' && req.method == 'DELETE') {
          return http.Response(jsonEncode({'response': 'deleted'}), 200);
        }
        return http.Response('Not found', 404);
      }),
    );

    final uploaded = await ApiService.uploadDocument(
      title: 'Society Bylaws 2026',
      category: 'Bylaws',
      description: 'Cooperative bylaws',
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'bylaws.pdf',
    );
    expect(uploaded.title, 'Society Bylaws 2026');
    expect(uploaded.formattedSize, '1.0 KB');

    final docs = await ApiService.getDocuments(category: 'Bylaws');
    expect(docs.single.fileUrl, '/uploads/doc_abc.pdf');

    await ApiService.deleteDocument(4);
  });

  test('assets and AMC lifecycle, service logging and deletion work', () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/assets' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 7,
                'name': 'Tower A Lift',
                'category': 'Lift',
                'location': 'Wing A',
                'vendor_name': 'Kone',
                'vendor_phone': '9988776655',
                'amc_start': '2026-01-01',
                'amc_end': '2026-12-31',
                'annual_cost': 45000,
                'last_service_on': '2026-09-01',
                'next_service_on': '2026-12-31',
                'notes': 'Quarterly check',
                'days_to_expiry': 8,
                'amc_status': 'Expiring Soon',
                'service_due': false,
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/assets/7/service' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 7,
              'name': 'Tower A Lift',
              'category': 'Lift',
              'location': 'Wing A',
              'vendor_name': 'Kone',
              'vendor_phone': '9988776655',
              'amc_start': '2026-01-01',
              'amc_end': '2026-12-31',
              'annual_cost': 45000,
              'last_service_on': '2026-12-23',
              'next_service_on': '2027-03-23',
              'notes': 'Inspected cables',
              'days_to_expiry': 8,
              'amc_status': 'Expiring Soon',
              'service_due': false,
            }),
            200,
          );
        }
        if (req.url.path == '/assets/7' && req.method == 'PUT') {
          return http.Response(
            jsonEncode({
              'id': 7,
              'name': 'Tower A Lift',
              'category': 'Lift',
              'location': 'Wing A',
              'vendor_name': 'Kone',
              'vendor_phone': '9988776655',
              'amc_start': '2027-01-01',
              'amc_end': '2027-12-31',
              'annual_cost': 48000,
              'last_service_on': '2026-12-23',
              'next_service_on': '2027-03-23',
              'notes': 'Renewed 1yr',
              'days_to_expiry': 373,
              'amc_status': 'Active',
              'service_due': false,
            }),
            200,
          );
        }
        if (req.url.path == '/assets/7' && req.method == 'DELETE') {
          return http.Response(jsonEncode({'response': 'deleted'}), 200);
        }
        return http.Response('Not found', 404);
      }),
    );

    final list = await ApiService.getAssets();
    expect(list.single.isExpiringSoon, isTrue);
    expect(list.single.needsAttention, isTrue);

    final serviced = await ApiService.logAssetService(
      7,
      serviceDate: '2026-12-23',
      nextServiceOn: '2027-03-23',
      notes: 'Inspected cables',
    );
    expect(serviced.lastServiceOn, '2026-12-23');

    final renewed = await ApiService.updateAsset(7, {
      'amc_end': '2027-12-31',
      'annual_cost': 48000,
    });
    expect(renewed.amcStatus, 'Active');
    expect(renewed.needsAttention, isFalse);

    await ApiService.deleteAsset(7);
  });

  test('late-payment billing rules, penalty batch and waive work', () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/maintenance/apply-penalties' &&
            req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'updated': 3,
              'total_penalty_added': 450,
              'as_of_date': '2026-12-23',
            }),
            200,
          );
        }
        if (req.url.path == '/maintenance/9/waive-penalty' &&
            req.method == 'POST') {
          return http.Response(
            jsonEncode({'response': 'penalty waived', 'amount': 1500}),
            200,
          );
        }
        if (req.url.path == '/settings' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'society_name': 'Griha',
              'upi_id': 'griha@okaxis',
              'default_monthly_fee': 1500,
              'due_day': 10,
              'grace_days': 5,
              'late_fee_type': 'percent',
              'late_fee_value': 10,
              'auto_penalty_enabled': true,
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final settings = await ApiService.getSettings();
    expect(settings.dueDay, 10);
    expect(settings.graceDays, 5);
    expect(settings.autoPenaltyEnabled, isTrue);
    expect(settings.penaltyRuleSummary, contains('10% late fee'));

    final res = await ApiService.applyLatePenalties(asOfDate: '2026-12-23');
    expect(res['updated'], 3);
    expect(res['total_penalty_added'], 450);

    final waived = await ApiService.waiveMaintenancePenalty(9);
    expect(waived['amount'], 1500);
  });

  test('complaint SLA escalation and resident resolution ratings work',
      () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/complaints/12/escalate' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['note'], 'Water flooding');
          return http.Response(
            jsonEncode({
              'id': 12,
              'houseno': 'A101',
              'title': 'Pipe burst',
              'description': 'Main line',
              'date': '2026-12-18',
              'status': 'Pending',
              'priority': 'Urgent',
              'sla_due_date': '2026-12-19',
              'sla_breached': true,
              'escalated': true,
              'escalation_note': 'Water flooding',
            }),
            200,
          );
        }
        if (req.url.path == '/complaints/12/rate' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['rating'], 5);
          return http.Response(
            jsonEncode({
              'id': 12,
              'houseno': 'A101',
              'title': 'Pipe burst',
              'description': 'Main line',
              'date': '2026-12-18',
              'status': 'Resolved',
              'priority': 'Urgent',
              'sla_due_date': '2026-12-19',
              'sla_breached': false,
              'escalated': true,
              'resident_rating': 5,
              'resident_review': 'Fixed swiftly',
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final esc = await ApiService.escalateComplaint(12, note: 'Water flooding');
    expect(esc.escalated, isTrue);
    expect(esc.slaBreached, isTrue);
    expect(esc.priority, 'Urgent');

    final rated = await ApiService.rateComplaint(
      12,
      rating: 5,
      review: 'Fixed swiftly',
    );
    expect(rated.residentRating, 5);
    expect(rated.residentReview, 'Fixed swiftly');
  });

  test('resident marketplace CRUD and status toggles work', () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/marketplace' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 3,
              'houseno': 'A101',
              'familyname': 'Sharma',
              'listing_type': 'For Sale',
              'title': 'Study Desk',
              'description': 'Wooden',
              'price': 1800,
              'contact_phone': '9988776655',
              'status': 'Open',
              'created_at': '2026-12-23',
            }),
            200,
          );
        }
        if (req.url.path == '/marketplace' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'id': 3,
                'houseno': 'A101',
                'familyname': 'Sharma',
                'listing_type': 'For Sale',
                'title': 'Study Desk',
                'description': 'Wooden',
                'price': 1800,
                'contact_phone': '9988776655',
                'status': 'Open',
                'created_at': '2026-12-23',
              },
            ]),
            200,
          );
        }
        if (req.url.path == '/marketplace/3/status' && req.method == 'PUT') {
          return http.Response(
            jsonEncode({
              'id': 3,
              'houseno': 'A101',
              'familyname': 'Sharma',
              'listing_type': 'For Sale',
              'title': 'Study Desk',
              'description': 'Wooden',
              'price': 1800,
              'contact_phone': '9988776655',
              'status': 'Closed',
              'created_at': '2026-12-23',
            }),
            200,
          );
        }
        if (req.url.path == '/marketplace/3' && req.method == 'DELETE') {
          return http.Response(jsonEncode({'response': 'deleted'}), 200);
        }
        return http.Response('Not found', 404);
      }),
    );

    final created = await ApiService.createMarketplacePost({
      'listing_type': 'For Sale',
      'title': 'Study Desk',
      'price': 1800,
    });
    expect(created.isOpen, isTrue);

    final posts = await ApiService.getMarketplacePosts();
    expect(posts.single.price, 1800);

    final closed = await ApiService.updateMarketplaceStatus(3, 'Closed');
    expect(closed.isOpen, isFalse);
    expect(closed.status, 'Closed');

    await ApiService.deleteMarketplacePost(3);
  });

  test('committee role capability flags separate Chairman, Secretary, Treasurer, Joint Sec and Facility duties',
      () {
    const chair = MemberCredential(
        houseno: 'C001', familyname: 'Chairman', role: 'chairman');
    const sec = MemberCredential(
        houseno: 'S001', familyname: 'Secretary', role: 'secretary');
    const treas = MemberCredential(
        houseno: 'T001', familyname: 'Treasurer', role: 'treasurer');
    const jsec = MemberCredential(
        houseno: 'J001', familyname: 'Joint Secretary', role: 'joint_secretary');
    const fac = MemberCredential(
        houseno: 'F001', familyname: 'Facility Head', role: 'facility');

    expect(chair.isCommittee, isTrue);
    expect(chair.canManageRoles, isTrue);
    expect(chair.canManageExecutiveAdmin, isTrue);
    expect(chair.canManageFinance, isTrue);
    expect(chair.canManageMembers, isTrue);

    expect(sec.canManageMembers, isTrue);
    expect(sec.canManageNotices, isTrue);
    expect(sec.canManageAllDocuments, isTrue);
    expect(sec.canManageFinance, isFalse);
    expect(sec.canManageRoles, isFalse);

    expect(treas.canManageFinance, isTrue);
    expect(treas.canManageAssets, isTrue);
    expect(treas.canManageAuditDocuments, isTrue);
    expect(treas.canManageAllDocuments, isFalse);
    expect(treas.canManageMembers, isFalse);
    expect(treas.canManageNotices, isFalse);
    expect(treas.canManageComplaints, isFalse);

    expect(jsec.isCommittee, isTrue);
    expect(jsec.canManageNotices, isTrue);
    expect(jsec.canManageAllDocuments, isTrue);
    expect(jsec.canManageComplaints, isTrue);
    expect(jsec.canManageMembers, isFalse);
    expect(jsec.canManageAssets, isFalse);

    expect(fac.isCommittee, isTrue);
    expect(fac.canManageAssets, isTrue);
    expect(fac.canManageContacts, isTrue);
    expect(fac.canManageComplaints, isTrue);
    expect(fac.canManageNotices, isFalse);
    expect(fac.canManageFinance, isFalse);
  });
}
