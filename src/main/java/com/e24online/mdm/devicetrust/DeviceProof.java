package com.e24online.mdm.devicetrust;

import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.spec.X509EncodedKeySpec;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;

public final class DeviceProof {
    private static final SecureRandom RANDOM = new SecureRandom();
    private DeviceProof() {}
    public static String secret() {
        byte[] bytes = new byte[32]; RANDOM.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }
    public static String hash(String value) { return hash(value.getBytes(StandardCharsets.UTF_8)); }
    public static String hash(byte[] value) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value)); }
        catch (GeneralSecurityException ex) { throw new IllegalStateException(ex); }
    }
    public static PublicKey publicKey(String spki) {
        try {
            byte[] bytes = Base64.getDecoder().decode(spki);
            PublicKey key = KeyFactory.getInstance("Ed25519").generatePublic(new X509EncodedKeySpec(bytes));
            if (!Arrays.equals(bytes, key.getEncoded())) throw new IllegalArgumentException("NON_CANONICAL_KEY");
            return key;
        } catch (GeneralSecurityException | IllegalArgumentException ex) { throw new IllegalArgumentException("INVALID_ED25519_KEY"); }
    }
    public static boolean verify(String spki, String message, String encodedSignature) {
        try {
            Signature verifier = Signature.getInstance("Ed25519");
            verifier.initVerify(publicKey(spki)); verifier.update(message.getBytes(StandardCharsets.UTF_8));
            return verifier.verify(Base64.getDecoder().decode(encodedSignature));
        } catch (GeneralSecurityException | IllegalArgumentException ex) { return false; }
    }
    public static String activation(String tenant, UUID session, String challenge) {
        return "24online-sidecar-activate-v1:"+tenant+":"+session+":"+challenge;
    }
    public static String assessment(String tenant, Assessment a) {
        return "24online-devicetrust-assessment-v1\n"+tenant+"\n"+a.deviceId()+"\n"+a.assessmentId()+"\n"+
            a.policyVersion()+"\n"+a.collectedAt().toEpochMilli()+"\n"+
            a.checks().stream().sorted(Comparator.comparing(Evidence::code)).map(e -> e.code()+":"+e.outcome())
                .reduce((x,y) -> x+"\n"+y).orElse("");
    }
}
