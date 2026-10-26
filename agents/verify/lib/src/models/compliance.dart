class Compliance {
  final String status, reasons, enrollment, device, subscriber, group;
  final int? score;
  final int? policyVersion;
  final DateTime? validUntil, collectedAt;
  final List<Map<String, dynamic>> findings;
  const Compliance({
    required this.status,
    required this.reasons,
    required this.enrollment,
    required this.device,
    this.subscriber = '',
    this.group = '',
    this.score,
    this.policyVersion,
    this.validUntil,
    this.collectedAt,
    this.findings = const [],
  });
  factory Compliance.fromJson(Map<String, dynamic> json) {
    final parsed = json['posture_status']?.toString() ?? 'UNKNOWN';
    return Compliance(
      status: ['COMPLIANT', 'NON_COMPLIANT', 'UNKNOWN'].contains(parsed)
          ? parsed
          : 'UNKNOWN',
      reasons: json['reasons']?.toString() ?? '',
      enrollment: json['enrollment_status']?.toString() ?? 'UNKNOWN',
      device: json['device_id']?.toString() ?? '',
      subscriber: json['subscriber_id']?.toString() ?? '',
      group: json['user_group']?.toString() ?? '',
      score:
          json['score'] is int &&
              (json['score'] as int) >= 0 &&
              (json['score'] as int) <= 100
          ? json['score'] as int
          : null,
      policyVersion: (json['policy_version'] as num?)?.toInt(),
      validUntil: DateTime.tryParse(json['valid_until']?.toString() ?? ''),
      collectedAt: DateTime.tryParse(json['collected_at']?.toString() ?? ''),
      findings: (json['findings'] as List? ?? [])
          .whereType<Map>()
          .map((v) => Map<String, dynamic>.from(v))
          .toList(),
    );
  }
  String currentStatus(DateTime now) =>
      enrollment != 'ACTIVE' ||
          validUntil == null ||
          !validUntil!.isAfter(now) ||
          (status != 'UNKNOWN' && score == null)
      ? 'UNKNOWN'
      : status;
  int? currentScore(DateTime now) =>
      currentStatus(now) == 'UNKNOWN' ? null : score;
  Compliance invalidated() => Compliance(
    status: 'UNKNOWN',
    reasons: 'AUTHORIZATION_OR_CONNECTIVITY_UNAVAILABLE',
    enrollment: enrollment,
    device: device,
  );
}
