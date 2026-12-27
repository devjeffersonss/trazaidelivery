import 'package:cloud_firestore/cloud_firestore.dart';

class SupportStatus {
  SupportStatus._();

  static const String open = 'aberto';
  static const String inProgress = 'em_atendimento';
  static const String resolved = 'resolvido';
  static const String closed = 'fechado';

  static String label(String status) {
    switch (status) {
      case open:
        return 'Aberto';
      case inProgress:
        return 'Em atendimento';
      case resolved:
        return 'Resolvido';
      case closed:
        return 'Fechado';
      default:
        return status;
    }
  }
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.userRole,
    required this.category,
    required this.subject,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.orderId,
    this.photo,
    this.adminReply,
  });

  final String id;
  final String userId;
  final String userName;
  final String userEmail;
  final String userRole;
  final String? orderId;
  final String? photo;
  final String category;
  final String subject;
  final String description;
  final String status;
  final String? adminReply;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isClosed => status == SupportStatus.closed;

  factory SupportTicket.fromMap(String id, Map<String, dynamic> data) {
    final createdRaw = data['createdAt'];
    final updatedRaw = data['updatedAt'];
    final created =
        createdRaw is Timestamp ? createdRaw.toDate() : DateTime.now();
    final updated = updatedRaw is Timestamp ? updatedRaw.toDate() : created;

    return SupportTicket(
      id: id,
      userId: data['userId'] as String? ?? '',
      userName: data['userName'] as String? ?? 'Usuário',
      userEmail: data['userEmail'] as String? ?? '',
      userRole: data['userRole'] as String? ?? 'cliente',
      orderId: data['orderId'] as String?,
      photo: data['photo'] as String?,
      category: data['category'] as String? ?? 'Outro',
      subject: data['subject'] as String? ?? '',
      description: data['description'] as String? ?? '',
      status: data['status'] as String? ?? SupportStatus.open,
      adminReply: data['adminReply'] as String?,
      createdAt: created,
      updatedAt: updated,
    );
  }
}

class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String senderRole; // 'usuario' | 'suporte'
  final String text;
  final DateTime createdAt;

  bool get isSupport => senderRole == 'suporte';

  factory SupportMessage.fromMap(String id, Map<String, dynamic> data) {
    final createdRaw = data['createdAt'];
    return SupportMessage(
      id: id,
      senderId: data['senderId'] as String? ?? '',
      senderName: data['senderName'] as String? ?? '',
      senderRole: data['senderRole'] as String? ?? 'usuario',
      text: data['text'] as String? ?? '',
      createdAt:
          createdRaw is Timestamp ? createdRaw.toDate() : DateTime.now(),
    );
  }
}
