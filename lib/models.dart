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
  final String societyId;

  const MemberCredential({
    required this.houseno,
    required this.familyname,
    required this.role,
    this.mustChangePassword = false,
    this.societyId = 'DEFAULT',
  });

  factory MemberCredential.fromJson(Map<String, dynamic> j) => MemberCredential(
        houseno: j['houseno'] ?? '',
        familyname: j['familyname'] ?? '',
        role: j['role'] ?? 'member',
        mustChangePassword: j['must_change_password'] == true ||
            j['must_change_password'] == 1,
        societyId: j['society_id'] ?? 'DEFAULT',
      );

  Map<String, dynamic> toJson() => {
        'houseno': houseno,
        'familyname': familyname,
        'role': role,
        'must_change_password': mustChangePassword,
        'society_id': societyId,
      };

  bool get isChairman => role == 'chairman';
  bool get isSecretary => role == 'secretary';
  bool get isTreasurer => role == 'treasurer';
  bool get isJointSecretary => role == 'joint_secretary';
  bool get isFacility => role == 'facility';
  bool get isGuard => role == 'guard';

  bool get isCommittee =>
      isChairman ||
      isSecretary ||
      isTreasurer ||
      isJointSecretary ||
      isFacility;

  bool get canManageMembers => isChairman || isSecretary;
  bool get canManageRoles => isChairman;
  bool get canManageExecutiveAdmin => isChairman;
  bool get canManageFinance => isChairman || isTreasurer;
  bool get canManageNotices => isChairman || isSecretary || isJointSecretary;
  bool get canManagePollsAmenities =>
      isChairman || isSecretary || isJointSecretary;
  bool get canManageAllDocuments =>
      isChairman || isSecretary || isJointSecretary;
  bool get canManageAuditDocuments => canManageAllDocuments || isTreasurer;
  bool get canManageComplaints =>
      isChairman || isSecretary || isJointSecretary || isFacility;
  bool get canManageAssets =>
      isChairman || isSecretary || isTreasurer || isFacility;
  bool get canManageContacts => isChairman || isSecretary || isFacility;
  bool get canModerateMarketplace =>
      isChairman || isSecretary || isJointSecretary || isFacility;

  String get roleDisplayTitle {
    switch (role) {
      case 'chairman':
        return 'Chairman';
      case 'secretary':
        return 'Secretary';
      case 'treasurer':
        return 'Treasurer';
      case 'joint_secretary':
        return 'Joint Secretary';
      case 'facility':
        return 'Facility Head';
      case 'guard':
        return 'Gate Guard';
      default:
        return 'Resident';
    }
  }

  String get roleShortBadge {
    switch (role) {
      case 'chairman':
        return 'CHAIRMAN';
      case 'secretary':
        return 'SECRETARY';
      case 'treasurer':
        return 'TREASURER';
      case 'joint_secretary':
        return 'JOINT SEC';
      case 'facility':
        return 'FACILITY';
      case 'guard':
        return 'GUARD';
      default:
        return houseno.toUpperCase();
    }
  }

  String get roleResponsibilitySummary {
    switch (role) {
      case 'chairman':
        return 'Full society oversight, role appointments & executive approvals';
      case 'secretary':
        return 'Members, Notices, Complaints SLA, Document Vault & Governance';
      case 'treasurer':
        return 'Dues Ledger, Late Penalties, Expenses, Payment Rules & Audit Docs';
      case 'joint_secretary':
        return 'Community Hub, Bylaws/Vault, Notices & Resident Grievances';
      case 'facility':
        return 'Complaints SLA, Assets & AMC Tracker, Daily Help, Gate & SOS';
      default:
        return 'Society Management';
    }
  }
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
  String? photoUrl;
  final String priority;
  final String? slaDueDate;
  final bool slaBreached;
  final bool escalated;
  final String? escalatedAt;
  final String? escalationNote;
  final int? residentRating;
  final String? residentReview;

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
    this.photoUrl,
    this.priority = 'Medium',
    this.slaDueDate,
    this.slaBreached = false,
    this.escalated = false,
    this.escalatedAt,
    this.escalationNote,
    this.residentRating,
    this.residentReview,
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
        photoUrl: j['photo_url'] as String?,
        priority: j['priority'] ?? 'Medium',
        slaDueDate: j['sla_due_date'] as String?,
        slaBreached: j['sla_breached'] == true,
        escalated: j['escalated'] == true,
        escalatedAt: j['escalated_at'] as String?,
        escalationNote: j['escalation_note'] as String?,
        residentRating: (j['resident_rating'] as num?)?.toInt(),
        residentReview: j['resident_review'] as String?,
      );
}

class Maintenance {
  final int? id;
  final String houseno;
  final String month;
  final String year;
  final double amount;
  final double baseAmount;
  final double penaltyAmount;
  final String? dueDate;
  final String? penaltyAppliedAt;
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
    double? baseAmount,
    this.penaltyAmount = 0,
    this.dueDate,
    this.penaltyAppliedAt,
    required this.status,
    this.paidDate,
    this.transactionId,
    this.paymentNote,
    this.familyname,
  }) : baseAmount = (baseAmount == null || baseAmount == 0) ? amount : baseAmount;

  bool get hasPenalty => penaltyAmount > 0;

  factory Maintenance.fromJson(Map<String, dynamic> j) => Maintenance(
        id: j['id'] as int?,
        houseno: j['houseno'] ?? '',
        month: j['month'] ?? '',
        year: j['year'] ?? '',
        amount: (j['amount'] ?? 0).toDouble(),
        baseAmount: (j['base_amount'] as num?)?.toDouble(),
        penaltyAmount: (j['penalty_amount'] as num?)?.toDouble() ?? 0,
        dueDate: j['due_date'] as String?,
        penaltyAppliedAt: j['penalty_applied_at'] as String?,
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
  final int dueDay;
  final int graceDays;
  final String lateFeeType;
  final double lateFeeValue;
  final bool autoPenaltyEnabled;

  const SocietySettings({
    this.societyName = 'Griha Society',
    this.upiId = 'societyupi@okaxis',
    this.bankName = '',
    this.accountNumber = '',
    this.ifscCode = '',
    this.defaultMonthlyFee = 1500,
    this.dueDay = 10,
    this.graceDays = 5,
    this.lateFeeType = 'flat',
    this.lateFeeValue = 100,
    this.autoPenaltyEnabled = false,
  });

  String get penaltyRuleSummary {
    final feeText = lateFeeType == 'percent'
        ? '${lateFeeValue.toStringAsFixed(lateFeeValue % 1 == 0 ? 0 : 1)}% late fee'
        : '₹${lateFeeValue.toStringAsFixed(0)} flat late fee';
    return 'Due ${dueDay}th · ${graceDays}d grace · $feeText';
  }

  factory SocietySettings.fromJson(Map<String, dynamic> j) => SocietySettings(
        societyName: j['society_name'] ?? 'Griha Society',
        upiId: j['upi_id'] ?? 'societyupi@okaxis',
        bankName: j['bank_name'] ?? '',
        accountNumber: j['account_number'] ?? '',
        ifscCode: j['ifsc_code'] ?? '',
        defaultMonthlyFee: (j['default_monthly_fee'] ?? 1500).toDouble(),
        dueDay: (j['due_day'] as num?)?.toInt() ?? 10,
        graceDays: (j['grace_days'] as num?)?.toInt() ?? 5,
        lateFeeType: (j['late_fee_type'] ?? 'flat').toString(),
        lateFeeValue: (j['late_fee_value'] as num?)?.toDouble() ?? 100,
        autoPenaltyEnabled: j['auto_penalty_enabled'] == true,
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

class SocietyInfo {
  final String id;
  final String name;
  final String city;
  final String createdAt;

  const SocietyInfo({
    required this.id,
    required this.name,
    required this.city,
    required this.createdAt,
  });

  factory SocietyInfo.fromJson(Map<String, dynamic> j) => SocietyInfo(
        id: j['id'] ?? 'DEFAULT',
        name: j['name'] ?? '',
        city: j['city'] ?? '',
        createdAt: j['created_at'] ?? '',
      );
}

class SocietyPoll {
  final int id;
  final String question;
  final List<String> options;
  final List<int> counts;
  final int totalVotes;
  final int? myVote;
  final String closesOn;
  final String createdBy;
  final String createdAt;
  final bool isClosed;

  const SocietyPoll({
    required this.id,
    required this.question,
    required this.options,
    required this.counts,
    required this.totalVotes,
    this.myVote,
    required this.closesOn,
    required this.createdBy,
    required this.createdAt,
    required this.isClosed,
  });

  factory SocietyPoll.fromJson(Map<String, dynamic> j) => SocietyPoll(
        id: j['id'] as int? ?? 0,
        question: j['question'] ?? '',
        options: (j['options'] as List? ?? []).map((e) => '$e').toList(),
        counts: (j['counts'] as List? ?? [])
            .map((e) => (e as num).toInt())
            .toList(),
        totalVotes: (j['total_votes'] as num? ?? 0).toInt(),
        myVote: j['my_vote'] as int?,
        closesOn: j['closes_on'] ?? '',
        createdBy: j['created_by'] ?? '',
        createdAt: j['created_at'] ?? '',
        isClosed: j['is_closed'] == true || j['is_closed'] == 1,
      );
}

class Amenity {
  final int id;
  final String name;
  final String location;
  final String bookingNote;

  const Amenity({
    required this.id,
    required this.name,
    required this.location,
    required this.bookingNote,
  });

  factory Amenity.fromJson(Map<String, dynamic> j) => Amenity(
        id: j['id'] as int? ?? 0,
        name: j['name'] ?? '',
        location: j['location'] ?? '',
        bookingNote: j['booking_note'] ?? '',
      );
}

class AmenityBooking {
  final int id;
  final int amenityId;
  final String amenityName;
  final String houseno;
  final String bookingDate;
  final String timeSlot;
  final String purpose;
  final String status;

  const AmenityBooking({
    required this.id,
    required this.amenityId,
    required this.amenityName,
    required this.houseno,
    required this.bookingDate,
    required this.timeSlot,
    required this.purpose,
    required this.status,
  });

  factory AmenityBooking.fromJson(Map<String, dynamic> j) => AmenityBooking(
        id: j['id'] as int? ?? 0,
        amenityId: j['amenity_id'] as int? ?? 0,
        amenityName: j['amenity_name'] ?? '',
        houseno: j['houseno'] ?? '',
        bookingDate: j['booking_date'] ?? '',
        timeSlot: j['time_slot'] ?? '',
        purpose: j['purpose'] ?? '',
        status: j['status'] ?? 'Confirmed',
      );
}

class DailyStaff {
  final int id;
  final String name;
  final String roleType;
  final String phone;
  final String badgeCode;
  final bool isInside;
  final String? lastCheckin;
  final String? lastCheckout;
  final List<String> assignedHouses;
  final double avgRating;
  final int reviewCount;
  final int? myRating;
  final String? myComment;

  const DailyStaff({
    required this.id,
    required this.name,
    required this.roleType,
    required this.phone,
    required this.badgeCode,
    required this.isInside,
    this.lastCheckin,
    this.lastCheckout,
    required this.assignedHouses,
    required this.avgRating,
    required this.reviewCount,
    this.myRating,
    this.myComment,
  });

  factory DailyStaff.fromJson(Map<String, dynamic> j) => DailyStaff(
        id: j['id'] as int? ?? 0,
        name: j['name'] ?? '',
        roleType: j['role_type'] ?? 'Maid',
        phone: j['phone'] ?? '',
        badgeCode: j['badge_code'] ?? '',
        isInside: j['is_inside'] == true,
        lastCheckin: j['last_checkin'] as String?,
        lastCheckout: j['last_checkout'] as String?,
        assignedHouses: (j['assigned_houses'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        avgRating: (j['avg_rating'] as num?)?.toDouble() ?? 0.0,
        reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
        myRating: (j['my_rating'] as num?)?.toInt(),
        myComment: j['my_comment'] as String?,
      );
}

class StaffAttendanceRecord {
  final int id;
  final int staffId;
  final String checkinTime;
  final String? checkoutTime;
  final String loggedBy;

  const StaffAttendanceRecord({
    required this.id,
    required this.staffId,
    required this.checkinTime,
    this.checkoutTime,
    required this.loggedBy,
  });

  factory StaffAttendanceRecord.fromJson(Map<String, dynamic> j) =>
      StaffAttendanceRecord(
        id: j['id'] as int? ?? 0,
        staffId: (j['staff_id'] as num?)?.toInt() ?? 0,
        checkinTime: j['checkin_time'] ?? '',
        checkoutTime: j['checkout_time'] as String?,
        loggedBy: j['logged_by'] ?? '',
      );
}

class SosAlert {
  final int id;
  final String houseno;
  final String familyname;
  final String category;
  final String note;
  final String status;
  final String createdAt;
  final String? acknowledgedBy;
  final String? acknowledgedAt;
  final String? resolvedBy;
  final String? resolvedAt;

  const SosAlert({
    required this.id,
    required this.houseno,
    required this.familyname,
    required this.category,
    required this.note,
    required this.status,
    required this.createdAt,
    this.acknowledgedBy,
    this.acknowledgedAt,
    this.resolvedBy,
    this.resolvedAt,
  });

  bool get isActive => status == 'Active';
  bool get isAcknowledged => status == 'Acknowledged';
  bool get isOpen => isActive || isAcknowledged;

  factory SosAlert.fromJson(Map<String, dynamic> j) => SosAlert(
        id: j['id'] as int? ?? 0,
        houseno: j['houseno'] ?? '',
        familyname: j['familyname'] ?? '',
        category: j['category'] ?? 'Security',
        note: j['note'] ?? '',
        status: j['status'] ?? 'Active',
        createdAt: j['created_at'] ?? '',
        acknowledgedBy: j['acknowledged_by'] as String?,
        acknowledgedAt: j['acknowledged_at'] as String?,
        resolvedBy: j['resolved_by'] as String?,
        resolvedAt: j['resolved_at'] as String?,
      );
}

class SocietyDocument {
  final int id;
  final String title;
  final String category;
  final String description;
  final String fileName;
  final String fileUrl;
  final int fileSize;
  final String uploadedBy;
  final String createdAt;

  const SocietyDocument({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.fileName,
    required this.fileUrl,
    required this.fileSize,
    required this.uploadedBy,
    required this.createdAt,
  });

  bool get isImage {
    final lower = fileUrl.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  String get formattedSize {
    if (fileSize <= 0) return '';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory SocietyDocument.fromJson(Map<String, dynamic> j) => SocietyDocument(
        id: j['id'] as int? ?? 0,
        title: j['title'] ?? '',
        category: j['category'] ?? 'Bylaws',
        description: j['description'] ?? '',
        fileName: j['file_name'] ?? '',
        fileUrl: j['file_url'] ?? '',
        fileSize: (j['file_size'] as num?)?.toInt() ?? 0,
        uploadedBy: j['uploaded_by'] ?? '',
        createdAt: j['created_at'] ?? '',
      );
}

class SocietyAsset {
  final int id;
  final String name;
  final String category;
  final String location;
  final String vendorName;
  final String vendorPhone;
  final String amcStart;
  final String amcEnd;
  final double annualCost;
  final String lastServiceOn;
  final String nextServiceOn;
  final String notes;
  final int? daysToExpiry;
  final String amcStatus;
  final bool serviceDue;

  const SocietyAsset({
    required this.id,
    required this.name,
    required this.category,
    required this.location,
    required this.vendorName,
    required this.vendorPhone,
    required this.amcStart,
    required this.amcEnd,
    required this.annualCost,
    required this.lastServiceOn,
    required this.nextServiceOn,
    required this.notes,
    this.daysToExpiry,
    required this.amcStatus,
    required this.serviceDue,
  });

  bool get isExpired => amcStatus == 'Expired';
  bool get isExpiringSoon => amcStatus == 'Expiring Soon';
  bool get needsAttention => isExpired || isExpiringSoon || serviceDue;

  factory SocietyAsset.fromJson(Map<String, dynamic> j) => SocietyAsset(
        id: j['id'] as int? ?? 0,
        name: j['name'] ?? '',
        category: j['category'] ?? 'Lift',
        location: j['location'] ?? '',
        vendorName: j['vendor_name'] ?? '',
        vendorPhone: j['vendor_phone'] ?? '',
        amcStart: j['amc_start'] ?? '',
        amcEnd: j['amc_end'] ?? '',
        annualCost: (j['annual_cost'] as num?)?.toDouble() ?? 0,
        lastServiceOn: j['last_service_on'] ?? '',
        nextServiceOn: j['next_service_on'] ?? '',
        notes: j['notes'] ?? '',
        daysToExpiry: (j['days_to_expiry'] as num?)?.toInt(),
        amcStatus: j['amc_status'] ?? 'Active',
        serviceDue: j['service_due'] == true,
      );
}

class MarketplacePost {
  final int id;
  final String houseno;
  final String familyname;
  final String listingType;
  final String title;
  final String description;
  final double price;
  final String contactPhone;
  final String status;
  final String createdAt;

  const MarketplacePost({
    required this.id,
    required this.houseno,
    required this.familyname,
    required this.listingType,
    required this.title,
    required this.description,
    required this.price,
    required this.contactPhone,
    required this.status,
    required this.createdAt,
  });

  bool get isOpen => status == 'Open';

  factory MarketplacePost.fromJson(Map<String, dynamic> j) => MarketplacePost(
        id: j['id'] as int? ?? 0,
        houseno: j['houseno'] ?? '',
        familyname: j['familyname'] ?? '',
        listingType: j['listing_type'] ?? 'For Sale',
        title: j['title'] ?? '',
        description: j['description'] ?? '',
        price: (j['price'] as num?)?.toDouble() ?? 0,
        contactPhone: j['contact_phone'] ?? '',
        status: j['status'] ?? 'Open',
        createdAt: j['created_at'] ?? '',
      );
}
