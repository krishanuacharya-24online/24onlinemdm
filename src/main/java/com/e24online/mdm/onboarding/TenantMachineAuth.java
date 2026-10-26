package com.e24online.mdm.onboarding;

import com.e24online.mdm.devicetrust.*;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;
import java.time.*;
import java.sql.Timestamp;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustStore.error;

@Service
public class TenantMachineAuth {
    private final TrustStore db;
    private final BCryptPasswordEncoder kdf = new BCryptPasswordEncoder(12);
    private final String dummyHash = kdf.encode(DeviceProof.secret());
    public TenantMachineAuth(TrustStore db) { this.db=db; }

    /** Credentials are id.randomSecret; only the KDF hash and public credential ID are persisted. */
    public String require(String tenant, String secret, String scope) {
        if (tenant == null || !tenant.matches("[a-z0-9][a-z0-9._-]{2,63}") || secret == null || secret.length() > 128)
            throw error(HttpStatus.UNAUTHORIZED,"INVALID_TENANT_CREDENTIAL");
        UUID id;
        String raw;
        try { String[] parts=secret.split("\\.", -1); id=UUID.fromString(parts[0]); raw=parts[1];
            if(parts.length!=2 || !raw.matches("[A-Za-z0-9_-]{43}")) throw new IllegalArgumentException();
        } catch (RuntimeException ex) { throw error(HttpStatus.UNAUTHORIZED,"INVALID_TENANT_CREDENTIAL"); }
        var rows=db.jdbc.queryForList("""
            SELECT c.* FROM devicetrust_machine_credential c JOIN tenant_master t ON t.tenant_id=c.tenant_id
            WHERE c.credential_id=? AND c.tenant_id=? AND c.revoked_at IS NULL
              AND c.expires_at>now() AND t.status='ACTIVE' AND NOT t.is_deleted
            """,id,tenant);
        String hash=rows.isEmpty()?dummyHash:(String)rows.getFirst().get("secret_hash");
        boolean valid=kdf.matches(raw,hash);
        if (!valid || rows.isEmpty()) throw error(HttpStatus.UNAUTHORIZED,"INVALID_TENANT_CREDENTIAL");
        if (!Arrays.asList(((String)rows.getFirst().get("scopes")).split(",")).contains(scope))
            throw error(HttpStatus.FORBIDDEN,"MISSING_CREDENTIAL_SCOPE");
        db.jdbc.update("UPDATE devicetrust_machine_credential SET last_used_at=now() WHERE credential_id=?",id);
        return tenant;
    }
    public Map<String,Object> rotate(String tenant, String actor, int ttlDays, int graceSeconds) {
        String raw=DeviceProof.secret(); String hash=kdf.encode(raw); UUID id=UUID.randomUUID();
        return db.transaction(() -> {
            db.one("SELECT tenant_id FROM tenant_master WHERE tenant_id=? AND status='ACTIVE' AND NOT is_deleted FOR UPDATE",tenant);
            db.jdbc.update("UPDATE devicetrust_machine_credential SET expires_at=LEAST(expires_at,?) WHERE tenant_id=? AND revoked_at IS NULL",
                Timestamp.from(Instant.now().plusSeconds(graceSeconds)),tenant);
            Instant expires=Instant.now().plus(Duration.ofDays(ttlDays));
            db.jdbc.update("""
                INSERT INTO devicetrust_machine_credential(credential_id,tenant_id,secret_hash,scopes,expires_at,created_by)
                VALUES (?,?,?,'onboarding,policy,reporting,lifecycle',?,?)
                """,id,tenant,hash,Timestamp.from(expires),actor);
            db.audit(tenant,"CREDENTIAL_ISSUED",actor,id.toString());
            return Map.of("credential_id",id,"tenant_id",tenant,"tenant_secret",id+"."+raw,"expires_at",expires);
        });
    }
    public Map<String,Object> revoke(String tenant, UUID id, String actor) {
        return db.transaction(() -> {
            db.one("SELECT credential_id FROM devicetrust_machine_credential WHERE tenant_id=? AND credential_id=? FOR UPDATE",tenant,id);
            db.jdbc.update("UPDATE devicetrust_machine_credential SET revoked_at=COALESCE(revoked_at,now()) WHERE tenant_id=? AND credential_id=?",tenant,id);
            db.audit(tenant,"CREDENTIAL_REVOKED",actor,id.toString());
            return Map.of("revoked",true);
        });
    }
}
