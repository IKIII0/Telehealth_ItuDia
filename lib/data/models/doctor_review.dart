/// Ulasan pasien untuk seorang dokter (satu ulasan per sesi konsultasi).
class DoctorReview {
  const DoctorReview({
    required this.id,
    required this.doctorId,
    required this.sessionId,
    required this.patientName,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  final String id;
  final String doctorId;
  final String sessionId;
  final String patientName;

  /// 1..5.
  final int rating;
  final String comment;
  final DateTime createdAt;

  /// Inisial nama pasien untuk avatar, mis. "Andi Wijaya" -> "AW".
  String get initials {
    final parts = patientName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}
