package com.e24online.mdm.devicetrust;

import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.List;
import java.util.Set;
import java.util.UUID;

/** Explicit JSON names keep the public contract independent of legacy Jackson settings. */
public final class TrustContracts {
    private TrustContracts() {}
    public enum Platform { WINDOWS, MACOS, LINUX, ANDROID, IOS }
    public enum Outcome { PASS, FAIL, UNKNOWN, NOT_SUPPORTED }
    public enum Status { COMPLIANT, NON_COMPLIANT, UNKNOWN }
    public record CheckRule(
        @JsonProperty("code") @NotBlank @Pattern(regexp="[A-Z][A-Z0-9_]{1,63}") String code,
        @JsonProperty("penalty") @Min(0) @Max(100) int penalty,
        @JsonProperty("mandatory") boolean mandatory,
        @JsonProperty("enabled") boolean enabled,
        @JsonProperty("platforms") @NotEmpty Set<@NotNull Platform> platforms,
        @JsonProperty("remediation") @NotBlank @Size(max=1000) String remediation) {}
    public record PolicyRequest(
        @JsonProperty("expectedVersion") @Min(0) long expectedVersion,
        @JsonProperty("passScore") @Min(0) @Max(100) int passScore,
        @JsonProperty("maxAgeSeconds") @Min(30) @Max(86400) int maxAgeSeconds,
        @JsonProperty("checks") @NotNull @Size(max=64) List<@NotNull @Valid CheckRule> checks) {}
    public record Policy(@JsonProperty("version") long version,
        @JsonProperty("passScore") int passScore,
        @JsonProperty("maxAgeSeconds") int maxAgeSeconds,
        @JsonProperty("checks") List<CheckRule> checks) {}
    public record Evidence(
        @JsonProperty("code") @NotBlank @Pattern(regexp="[A-Z][A-Z0-9_]{1,63}") String code,
        @JsonProperty("outcome") @NotNull Outcome outcome) {}
    public record Assessment(
        @JsonProperty("assessmentId") @NotNull UUID assessmentId,
        @JsonProperty("deviceId") @NotBlank @Size(max=255) String deviceId,
        @JsonProperty("policyVersion") @Positive long policyVersion,
        @JsonProperty("collectedAt") @NotNull Instant collectedAt,
        @JsonProperty("checks") @NotNull @Size(max=64) List<@NotNull @Valid Evidence> checks) {}
    public record Finding(String code, Outcome outcome, String remediation, String source) {}
    public record Evaluation(Status status, Integer score, String reasons, List<Finding> findings) {}
    public record StartSession(
        @JsonProperty("subscriberId") @NotBlank @Size(max=255) String subscriberId,
        @JsonProperty("portalSessionRef") @NotBlank @Size(max=255) String portalSessionRef,
        @JsonProperty("userGroup") @NotBlank @Size(max=100) String userGroup,
        @JsonProperty("identityCategory") @Pattern(regexp="INTERNAL|GUEST") @NotNull String identityCategory) {}
    public record Claim(
        @JsonProperty("launchTicket") @NotBlank @Size(max=128) String launchTicket,
        @JsonProperty("publicKeySpki") @NotBlank @Size(max=128) String publicKeySpki,
        @JsonProperty("agentId") @NotBlank @Size(max=255) String agentId,
        @JsonProperty("platform") @NotNull Platform platform,
        @JsonProperty("deviceLabel") @NotBlank @Size(max=255) String deviceLabel,
        @JsonProperty("deviceFingerprint") @NotBlank @Size(max=255) String deviceFingerprint) {}
    public record Approval(
        @JsonProperty("portalSessionRef") @NotBlank @Size(max=255) String portalSessionRef,
        @JsonProperty("keyFingerprint") @NotBlank @Pattern(regexp="[a-f0-9]{64}") String keyFingerprint) {}
    public record Activation(
        @JsonProperty("launchTicket") @NotBlank @Size(max=128) String launchTicket,
        @JsonProperty("challengeSignature") @NotBlank @Size(max=128) String challengeSignature) {}
    public record Installation(
        @JsonProperty("tenantId") @Pattern(regexp="[a-z0-9][a-z0-9._-]{2,63}") @NotNull String tenantId,
        @JsonProperty("name") @NotBlank @Size(max=255) String name) {}
    public record RotateCredential(
        @JsonProperty("ttlDays") @Min(1) @Max(365) int ttlDays,
        @JsonProperty("graceSeconds") @Min(0) @Max(3600) int graceSeconds) {}
}
