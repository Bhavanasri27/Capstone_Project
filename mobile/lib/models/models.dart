DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();
int _i(dynamic v) => (v as num).toInt();
String? _s(dynamic v) => v as String?;

class Apartment {
  Apartment({
    required this.name,
    this.tagline,
    this.address,
    required this.ownerName,
    required this.ownerPhone,
    this.ownerEmail,
  });
  final String name;
  final String? tagline;
  final String? address;
  final String ownerName;
  final String ownerPhone;
  final String? ownerEmail;

  factory Apartment.fromJson(Map<String, dynamic> j) => Apartment(
        name: j['name'] as String,
        tagline: _s(j['tagline']),
        address: _s(j['address']),
        ownerName: j['owner_name'] as String,
        ownerPhone: j['owner_phone'] as String,
        ownerEmail: _s(j['owner_email']),
      );
}

class EmergencyContact {
  EmergencyContact({required this.id, required this.name, required this.phone, required this.kind});
  final int id;
  final String name;
  final String phone;
  final String kind;

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
        id: _i(j['id']),
        name: j['name'] as String,
        phone: j['phone'] as String,
        kind: j['kind'] as String,
      );
}

class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.flatNumber,
    required this.language,
    required this.isActive,
    this.providerId,
    this.category,
  });
  final int id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String? flatNumber;
  final String language;
  final bool isActive;
  final int? providerId;
  final String? category;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: _i(j['id']),
        name: j['name'] as String,
        email: j['email'] as String,
        phone: j['phone'] as String,
        role: j['role'] as String,
        flatNumber: _s(j['flat_number']),
        language: (j['language'] as String?) ?? 'en',
        isActive: (j['is_active'] as bool?) ?? true,
        providerId: j['provider_id'] == null ? null : _i(j['provider_id']),
        category: _s(j['category']),
      );
}

class ServiceProviderInfo {
  ServiceProviderInfo({
    required this.id,
    required this.name,
    required this.phone,
    required this.category,
    this.description,
    this.experienceYears,
    this.languages,
    this.workingHours,
    this.completedJobs = 0,
    this.activeJobs = 0,
    this.memberSince,
    required this.isAvailable,
    required this.freeSlots,
    required this.available,
    this.nextSlot,
  });
  final int id;
  final String name;
  final String phone;
  final String category;
  final String? description;
  final int? experienceYears;
  final String? languages;
  final String? workingHours;
  final int completedJobs;
  final int activeJobs;
  final DateTime? memberSince;
  final bool isAvailable;
  final int freeSlots;
  final bool available;
  final DateTime? nextSlot;

  factory ServiceProviderInfo.fromJson(Map<String, dynamic> j) => ServiceProviderInfo(
        id: _i(j['id']),
        name: j['name'] as String,
        phone: j['phone'] as String,
        category: j['category'] as String,
        description: _s(j['description']),
        experienceYears: j['experience_years'] == null ? null : _i(j['experience_years']),
        languages: _s(j['languages']),
        workingHours: _s(j['working_hours']),
        completedJobs: j['completed_jobs'] == null ? 0 : _i(j['completed_jobs']),
        activeJobs: j['active_jobs'] == null ? 0 : _i(j['active_jobs']),
        memberSince: _dt(j['member_since']),
        isAvailable: j['is_available'] as bool,
        freeSlots: _i(j['free_slots']),
        available: j['available'] as bool,
        nextSlot: _dt(j['next_slot']),
      );
}

class Slot {
  Slot({required this.id, required this.start, required this.end, required this.isBooked});
  final int id;
  final DateTime start;
  final DateTime end;
  final bool isBooked;

  factory Slot.fromJson(Map<String, dynamic> j) => Slot(
        id: _i(j['id']),
        start: _dt(j['start_time'])!,
        end: _dt(j['end_time'])!,
        isBooked: j['is_booked'] as bool,
      );
}

class ProviderMe {
  ProviderMe({required this.provider, required this.slots});
  final ServiceProviderInfo provider;
  final List<Slot> slots;

  factory ProviderMe.fromJson(Map<String, dynamic> j) => ProviderMe(
        provider: ServiceProviderInfo.fromJson(j['provider'] as Map<String, dynamic>),
        slots: (j['slots'] as List)
            .map((e) => Slot.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Booking {
  Booking({
    required this.id,
    required this.residentName,
    this.residentFlat,
    required this.residentPhone,
    required this.providerName,
    required this.providerPhone,
    required this.category,
    required this.description,
    required this.status,
    this.start,
    this.end,
    this.complaintCode,
    required this.createdAt,
  });
  final int id;
  final String residentName;
  final String? residentFlat;
  final String residentPhone;
  final String providerName;
  final String providerPhone;
  final String category;
  final String description;
  final String status;
  final DateTime? start;
  final DateTime? end;
  final String? complaintCode;
  final DateTime createdAt;

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: _i(j['id']),
        residentName: j['resident_name'] as String,
        residentFlat: _s(j['resident_flat']),
        residentPhone: j['resident_phone'] as String,
        providerName: j['provider_name'] as String,
        providerPhone: j['provider_phone'] as String,
        category: j['category'] as String,
        description: j['description'] as String,
        status: j['status'] as String,
        start: _dt(j['scheduled_start']),
        end: _dt(j['scheduled_end']),
        complaintCode: _s(j['complaint_code']),
        createdAt: _dt(j['created_at'])!,
      );
}

class ComplaintEvent {
  ComplaintEvent({required this.status, this.note, required this.createdAt});
  final String status;
  final String? note;
  final DateTime createdAt;

  factory ComplaintEvent.fromJson(Map<String, dynamic> j) => ComplaintEvent(
        status: j['status'] as String,
        note: _s(j['note']),
        createdAt: _dt(j['created_at'])!,
      );
}

class Complaint {
  Complaint({
    required this.id,
    required this.code,
    required this.residentName,
    this.residentFlat,
    required this.category,
    required this.title,
    required this.description,
    required this.priority,
    required this.status,
    this.assignedProviderId,
    this.assignedProviderName,
    this.assignedProviderPhone,
    this.resolutionNotes,
    required this.createdAt,
    this.resolvedAt,
    required this.events,
  });
  final int id;
  final String code;
  final String residentName;
  final String? residentFlat;
  final String category;
  final String title;
  final String description;
  final String priority;
  final String status;
  final int? assignedProviderId;
  final String? assignedProviderName;
  final String? assignedProviderPhone;
  final String? resolutionNotes;
  final DateTime createdAt;
  final DateTime? resolvedAt;
  final List<ComplaintEvent> events;

  bool get isActive => status == 'open' || status == 'assigned' || status == 'in_progress';

  factory Complaint.fromJson(Map<String, dynamic> j) => Complaint(
        id: _i(j['id']),
        code: j['code'] as String,
        residentName: j['resident_name'] as String,
        residentFlat: _s(j['resident_flat']),
        category: j['category'] as String,
        title: j['title'] as String,
        description: j['description'] as String,
        priority: j['priority'] as String,
        status: j['status'] as String,
        assignedProviderId:
            j['assigned_provider_id'] == null ? null : _i(j['assigned_provider_id']),
        assignedProviderName: _s(j['assigned_provider_name']),
        assignedProviderPhone: _s(j['assigned_provider_phone']),
        resolutionNotes: _s(j['resolution_notes']),
        createdAt: _dt(j['created_at'])!,
        resolvedAt: _dt(j['resolved_at']),
        events: ((j['events'] as List?) ?? [])
            .map((e) => ComplaintEvent.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ComplaintCreated {
  ComplaintCreated({
    required this.complaint,
    required this.providerAvailable,
    required this.message,
    this.ownerContact,
  });
  final Complaint complaint;
  final bool providerAvailable;
  final String message;
  final Apartment? ownerContact;

  factory ComplaintCreated.fromJson(Map<String, dynamic> j) => ComplaintCreated(
        complaint: Complaint.fromJson(j['complaint'] as Map<String, dynamic>),
        providerAvailable: j['provider_available'] as bool,
        message: j['message'] as String,
        ownerContact: j['owner_contact'] == null
            ? null
            : Apartment.fromJson(j['owner_contact'] as Map<String, dynamic>),
      );
}

class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
  });
  final int id;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: _i(j['id']),
        title: j['title'] as String,
        body: j['body'] as String,
        isRead: j['is_read'] as bool,
        createdAt: _dt(j['created_at'])!,
      );
}

class ChatReply {
  ChatReply({
    required this.reply,
    this.category,
    required this.isEmergency,
    required this.suggestedAction,
    required this.providers,
    this.ownerContact,
  });
  final String reply;
  final String? category;
  final bool isEmergency;
  final String suggestedAction;
  final List<ServiceProviderInfo> providers;
  final Apartment? ownerContact;

  factory ChatReply.fromJson(Map<String, dynamic> j) => ChatReply(
        reply: j['reply'] as String,
        category: _s(j['category']),
        isEmergency: j['is_emergency'] as bool,
        suggestedAction: j['suggested_action'] as String,
        providers: ((j['available_providers'] as List?) ?? [])
            .map((e) => ServiceProviderInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
        ownerContact: j['owner_contact'] == null
            ? null
            : Apartment.fromJson(j['owner_contact'] as Map<String, dynamic>),
      );
}

class ChatHistoryItem {
  ChatHistoryItem({required this.role, required this.content});
  final String role;
  final String content;

  factory ChatHistoryItem.fromJson(Map<String, dynamic> j) =>
      ChatHistoryItem(role: j['role'] as String, content: j['content'] as String);
}

class AdminStats {
  AdminStats({
    required this.residents,
    required this.providers,
    required this.complaintsTotal,
    required this.complaintsByStatus,
    required this.bookingsTotal,
    required this.bookingsByStatus,
    required this.unassigned,
  });
  final int residents;
  final int providers;
  final int complaintsTotal;
  final Map<String, int> complaintsByStatus;
  final int bookingsTotal;
  final Map<String, int> bookingsByStatus;
  final int unassigned;

  static Map<String, int> _counts(dynamic m) =>
      (m as Map).map((k, v) => MapEntry(k as String, _i(v)));

  factory AdminStats.fromJson(Map<String, dynamic> j) => AdminStats(
        residents: _i(j['residents']),
        providers: _i(j['providers']),
        complaintsTotal: _i(j['complaints_total']),
        complaintsByStatus: _counts(j['complaints_by_status']),
        bookingsTotal: _i(j['bookings_total']),
        bookingsByStatus: _counts(j['bookings_by_status']),
        unassigned: _i(j['unassigned_complaints']),
      );
}
