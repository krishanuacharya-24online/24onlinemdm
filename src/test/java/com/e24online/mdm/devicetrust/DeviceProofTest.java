package com.e24online.mdm.devicetrust;

import org.junit.jupiter.api.Test;
import java.security.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;

class DeviceProofTest {
    @Test void actualEd25519ProofRejectsKeyAndMessageSubstitution() throws Exception {
        var pair=KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
        String spki=Base64.getEncoder().encodeToString(pair.getPublic().getEncoded());
        String message=DeviceProof.activation("tenant",UUID.randomUUID(),"challenge");
        var signer=Signature.getInstance("Ed25519"); signer.initSign(pair.getPrivate()); signer.update(message.getBytes(StandardCharsets.UTF_8));
        String signature=Base64.getEncoder().encodeToString(signer.sign());
        assertTrue(DeviceProof.verify(spki,message,signature));
        assertFalse(DeviceProof.verify(spki,message+"x",signature));
        assertFalse(DeviceProof.verify(Base64.getEncoder().encodeToString(KeyPairGenerator.getInstance("Ed25519").generateKeyPair().getPublic().getEncoded()),message,signature));
        assertThrows(IllegalArgumentException.class,() -> DeviceProof.publicKey("garbage"));
    }
}
