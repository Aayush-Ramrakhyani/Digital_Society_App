/*
 * models.dart
 *
 * All data model classes (plain Dart objects) used across the app.
 * Every class has a fromJson factory for deserialising REST API responses.
 * Passwords are never stored or transmitted on MemberCredential after
 * server-side JWT authentication.
 */

class MemberCredential {
  final String houseno;
  final String familyname;
  final String role;
  final bool mustChangePassword;

  const MemberCredential({
    required this.houseno,
    required this.familyname,
    required this.role,
    this.mustChangePassword = false,
  });

  factory MemberCredential.fromJson(Map<String, dynamic> j) => MemberCredential(
        houseno: j['houseno'] ?? '',
        familyname: j['familyname'] ?? '',
        role: j['role'] ?? 'member',
        mustChangePassword: j['must_change_password'] == true ||
            j['must_change_password'] == 1,
      );

  Map<String, dynamic> toJson() => {
        'houseno': houseno,
        'familyname': familyname,
        'role': role,
        'must_change_password': mustChangePassword,
      };

  bool get isCommittee =>
      role == 'chairman' || role == 'secretary' || role == 'treasurer';

  bool get isGuard => role == 'guard';
}

class FamilyMember {
  final int? id;
  final String name;
  final String contactno;
  final String age;
  final String gender;

  const FamilyMember({
    this.id,
    required this.name,
    required this.contactno,
    required this.age,
    required this.gender,
  });

  factory FamilyMember.fromJson(Map<String, dynamic> j) => FamilyMember(
        id: j['id'] as int?,
        name: j['name'] ?? '',
        contactno: j['contactno'] ?? '',
        age: j['age'] ?? '',
        gender: j['gender'] ?? '',
      );
}

class MemberWithFamily {
  final String houseno;
  final String familyname;
  final List<FamilyMember> family;

  const MemberWithFamily({
    required this.houseno,
    required this.familyname,
    required this.family,
  });

  factory MemberWithFamily.fromJson(Map<String, dynamic> j) => MemberWithFamily(
        houseno: j['houseno'] ?? '',
        familyname: j['familyname'] ?? '',
        family: (j['family'] as List? ?? [])
            .map((e) => FamilyMember.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Notice {
  final int? id;
  final String head;
  final String content;
  final String date;
  final String issueBy;

  const Notice({
    this.id,
    required this.head,
    required this.content,
    required this.date,
    required this.issueBy,
  });

  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
        id: j['id'] as int?,
        head: j['head'] ?? '',
        content: j['content'] ?? '',
        date: j['date'] ?? '',
        issueBy: j['issue_by'] ?? '',
      );
}

class Complaint {
  final int? id;
  final String houseno;
  final String title;
  final String description;
  final String date;
  String status;
  String? finishDate;
  String? action;
  String? feedback;

  Complaint({
    this.id,
    required this.houseno,
    required this.title,
    required this.description,
    required this.date,
    required this.status,
    this.finishDate,
    this.action,
    this.feedback,
  });

  factory Complaint.fromJson(Map<String, dynamic> j) => Complaint(
        id: j['id'] as int?,
        houseno: j['houseno'] ?? '',
        title: j['title'] ?? '',
        description: j['description'] ?? '',
        date: j['date'] ?? '',
        status: j['status'] ?? 'Pending',
        finishDate: j['finish_date'] as String?,
        action: j['action'] as String?,
        feedback: j['feedback'] as String?,
      );
}

class Maintenance {
  final int? id;
  final String houseno;
  final String month;
  final String year;
  final double amount;
  String status;
  String? paidDate;
  String? transactionId;
  String? paymentNote;
  String? familyname;

  Maintenance({
    this.id,
    required this.houseno,
    required this.month,
    required this.year,
    required this.amount,
    required this.status,
    this.paidDate,
    this.transactionId,
    this.paymentNote,
    this.familyname,
  });

  factory Maintenance.fromJson(Map<String, dynamic> j) => Maintenance(
        id: j['id'] as int?,
        houseno: j['houseno'] ?? '',
        month: j['month'] ?? '',
        year: j['year'] ?? '',
        amount: (j['amount'] ?? 0).toDouble(),
        status: j['status'] ?? 'Pending',
        paidDate: j['paid_date'] as String?,
        transactionId: j['transaction_id'] as String?,
        paymentNote: j['payment_note'] as String?,
        familyname: j['familyname'] as String?,
      );
}

class DashboardStats {
  final int totalMembers;
  final int pendingComplaints;
  final int totalComplaints;
  final int totalNotices;
  final int pendingMaintenance;

  const DashboardStats({
    required this.totalMembers,
    required this.pendingComplaints,
    required this.totalComplaints,
    required this.totalNotices,
    required this.pendingMaintenance,
  });

  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
        totalMembers: j['total_members'] ?? 0,
        pendingComplaints: j['pending_complaints'] ?? 0,
        totalComplaints: j['total_complaints'] ?? 0,
        totalNotices: j['total_notices'] ?? 0,
        pendingMaintenance: j['pending_maintenance'] ?? 0,
      );
}

class SocietySettings {
  final String societyName;
  final String upiId;
  final String bankName;
  final String accountNumber;
  final String ifscCode;
  final double defaultMonthlyFee;

  const SocietySettings({
    this.societyName = 'Griha Society',
    this.upiId = 'societyupi@okaxis',
    this.bankName = '',
    this.accountNumber = '',
    this.ifscCode = '',
    this.defaultMonthlyFee = 1500,
  });

  factory SocietySettings.fromJson(Map<String, dynamic> j) => SocietySettings(
        societyName: j['society_name'] ?? 'Griha Society',
        upiId: j['upi_id'] ?? 'societyupi@okaxis',
        bankName: j['bank_name'] ?? '',
        accountNumber: j['account_number'] ?? '',
        ifscCode: j['ifsc_code'] ?? '',
        defaultMonthlyFee: (j['default_monthly_fee'] ?? 1500).toDouble(),
      );
}

class SocietyExpense {
  final int? id;
  final String title;
  final String category;
  final double amount;
  final String date;
  final String paidTo;
  final String notes;
  final String recordedBy;

  const SocietyExpense({
    this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
    required this.paidTo,
    required this.notes,
    required this.recordedBy,
  });

  factory SocietyExpense.fromJson(Map<String, dynamic> j) => SocietyExpense(
        id: j['id'] as int?,
        title: j['title'] ?? '',
        category: j['category'] ?? 'Other',
        amount: (j['amount'] ?? 0).toDouble(),
        date: j['date'] ?? '',
        paidTo: j['paid_to'] ?? '',
        notes: j['notes'] ?? '',
        recordedBy: j['recorded_by'] ?? '',
      );
}

class ExpenseCategoryTotal {
  final String category;
  final double total;

  const ExpenseCategoryTotal({required this.category, required this.total});

  factory ExpenseCategoryTotal.fromJson(Map<String, dynamic> j) =>
      ExpenseCategoryTotal(
        category: j['category'] ?? 'Other',
        total: (j['total'] ?? 0).toDouble(),
      );
}

class FinanceSummary {
  final double totalBilled;
  final double totalCollected;
  final double totalPending;
  final int verifyingCount;
  final double totalExpenses;
  final double netBalance;
  final List<ExpenseCategoryTotal> expensesByCategory;

  const FinanceSummary({
    required this.totalBilled,
    required this.totalCollected,
    required this.totalPending,
    required this.verifyingCount,
    required this.totalExpenses,
    required this.netBalance,
    required this.expensesByCategory,
  });

  factory FinanceSummary.fromJson(Map<String, dynamic> j) => FinanceSummary(
        totalBilled: (j['total_billed'] ?? 0).toDouble(),
        totalCollected: (j['total_collected'] ?? 0).toDouble(),
        totalPending: (j['total_pending'] ?? 0).toDouble(),
        verifyingCount: j['verifying_count'] ?? 0,
        totalExpenses: (j['total_expenses'] ?? 0).toDouble(),
        netBalance: (j['net_balance'] ?? 0).toDouble(),
        expensesByCategory: (j['expenses_by_category'] as List? ?? [])
            .map((e) => ExpenseCategoryTotal.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class UnitSummary {
  final String houseno;
  final String familyname;

  const UnitSummary({required this.houseno, required this.familyname});

  factory UnitSummary.fromJson(Map<String, dynamic> j) => UnitSummary(
        houseno: j['houseno'] ?? '',
        familyname: j['familyname'] ?? '',
      );
}

class VisitorLog {
  final int? id;
  final String houseno;
  final String visitorName;
  final String phone;
  final String purpose;
  final String vehicleNo;
  final String passCode;
  final String status;
  final String? entryTime;
  final String? exitTime;
  final String loggedBy;

  const VisitorLog({
    this.id,
    required this.houseno,
    required this.visitorName,
    required this.phone,
    required this.purpose,
    required this.vehicleNo,
    required this.passCode,
    required this.status,
    this.entryTime,
    this.exitTime,
    required this.loggedBy,
  });

  factory VisitorLog.fromJson(Map<String, dynamic> j) => VisitorLog(
        id: j['id'] as int?,
        houseno: j['houseno'] ?? '',
        visitorName: j['visitor_name'] ?? '',
        phone: j['phone'] ?? '',
        purpose: j['purpose'] ?? 'Guest',
        vehicleNo: j['vehicle_no'] ?? '',
        passCode: j['pass_code'] ?? '',
        status: j['status'] ?? 'Inside',
        entryTime: j['entry_time'] as String?,
        exitTime: j['exit_time'] as String?,
        loggedBy: j['logged_by'] ?? '',
      );
}

class VehicleRecord {
  final int? id;
  final String houseno;
  final String plateNo;
  final String vehicleType;
  final String model;
  final String parkingSlot;
  final String? familyname;

  const VehicleRecord({
    this.id,
    required this.houseno,
    required this.plateNo,
    required this.vehicleType,
    required this.model,
    required this.parkingSlot,
    this.familyname,
  });

  factory VehicleRecord.fromJson(Map<String, dynamic> j) => VehicleRecord(
        id: j['id'] as int?,
        houseno: j['houseno'] ?? '',
        plateNo: j['plate_no'] ?? '',
        vehicleType: j['vehicle_type'] ?? '4-Wheeler',
        model: j['model'] ?? '',
        parkingSlot: j['parking_slot'] ?? '',
        familyname: j['familyname'] as String?,
      );
}

class EmergencyContact {
  final int? id;
  final String name;
  final String roleLabel;
  final String phone;
  final String availableHours;
  final bool isEmergency;

  const EmergencyContact({
    this.id,
    required this.name,
    required this.roleLabel,
    required this.phone,
    required this.availableHours,
    required this.isEmergency,
  });

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
        id: j['id'] as int?,
        name: j['name'] ?? '',
        roleLabel: j['role_label'] ?? '',
        phone: j['phone'] ?? '',
        availableHours: j['available_hours'] ?? '24x7',
        isEmergency: j['is_emergency'] == true || j['is_emergency'] == 1,
      );
}
