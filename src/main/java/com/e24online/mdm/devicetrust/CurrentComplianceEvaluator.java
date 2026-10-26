package com.e24online.mdm.devicetrust;

import java.time.Instant;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;

/** Pure evaluation: no repository, previous score, access action or historical delta. */
public final class CurrentComplianceEvaluator {
    public Evaluation evaluate(Policy policy, Platform platform, Assessment snapshot, Instant now) {
        if (policy == null || snapshot.policyVersion() != policy.version()) return unknown("POLICY_REASSESSMENT_REQUIRED");
        if (snapshot.collectedAt().isAfter(now.plusSeconds(30)) ||
            !snapshot.collectedAt().plusSeconds(policy.maxAgeSeconds()).isAfter(now)) return unknown("EVIDENCE_EXPIRED_OR_FUTURE");
        Map<String, Outcome> evidence = new HashMap<>();
        for (Evidence e : snapshot.checks()) {
            if (evidence.putIfAbsent(e.code(), e.outcome()) != null) throw new IllegalArgumentException("DUPLICATE_CHECK_CODE");
        }
        Set<String> definitions = new HashSet<>();
        int score = 100;
        boolean missing = false, mandatoryFailure = false;
        List<Finding> findings = new ArrayList<>();
        for (CheckRule rule : policy.checks()) {
            if (!definitions.add(rule.code())) throw new IllegalArgumentException("DUPLICATE_POLICY_CHECK");
            if (!rule.enabled() || !rule.platforms().contains(platform)) continue;
            Outcome outcome = evidence.getOrDefault(rule.code(), Outcome.UNKNOWN);
            // Unknown optional evidence is not a pass either: an incomplete configured snapshot is UNKNOWN.
            if (outcome == Outcome.UNKNOWN || outcome == Outcome.NOT_SUPPORTED) missing = true;
            if (outcome == Outcome.FAIL) {
                score -= rule.penalty();
                mandatoryFailure |= rule.mandatory();
            }
            findings.add(new Finding(rule.code(), outcome, rule.remediation(), "AGENT_SIGNED"));
        }
        if (findings.isEmpty()) return unknown("NO_APPLICABLE_CHECKS");
        Status status = mandatoryFailure ? Status.NON_COMPLIANT : missing ? Status.UNKNOWN :
            score >= policy.passScore() ? Status.COMPLIANT : Status.NON_COMPLIANT;
        String reasons = findings.stream().filter(f -> f.outcome() != Outcome.PASS)
            .map(f -> f.code()+":"+f.outcome()).reduce((a,b) -> a+";"+b).orElse("");
        return new Evaluation(status, status == Status.UNKNOWN ? null : Math.max(0, Math.min(100, score)), reasons, List.copyOf(findings));
    }
    public static Evaluation unknown(String reason) { return new Evaluation(Status.UNKNOWN, null, reason, List.of()); }
}
