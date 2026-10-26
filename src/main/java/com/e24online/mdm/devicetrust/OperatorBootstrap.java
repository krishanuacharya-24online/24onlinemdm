package com.e24online.mdm.devicetrust;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

/** Explicit install-time environment secret; never log or return the password. */
@Component
public class OperatorBootstrap implements ApplicationRunner {
    private final TrustStore db; private final PasswordEncoder encoder; private final String username,password;
    public OperatorBootstrap(TrustStore db,PasswordEncoder encoder,
        @Value("${devicetrust.bootstrap.username:}") String username,@Value("${devicetrust.bootstrap.password:}") String password) {
        this.db=db; this.encoder=encoder; this.username=username; this.password=password;
    }
    @Override public void run(ApplicationArguments args) {
        if(username.isBlank() && password.isBlank()) return;
        if(!username.matches("[A-Za-z0-9._-]{3,64}") || password.length()<16 || password.length()>64)
            throw new IllegalStateException("Bootstrap requires an operator name and a 16-64 character password");
        db.transaction(() -> {
            // Existing enabled operators cannot be reset by leaving installation variables configured.
            db.jdbc.update("""
                INSERT INTO auth_user(username,password_hash,role,status,created_by,modified_by)
                VALUES (?,?,'PRODUCT_ADMIN','ACTIVE','devicetrust-bootstrap','devicetrust-bootstrap')
                ON CONFLICT(username) DO UPDATE SET password_hash=EXCLUDED.password_hash,status='ACTIVE',
                  token_version=auth_user.token_version+1,modified_at=now(),modified_by='devicetrust-bootstrap'
                WHERE auth_user.role='PRODUCT_ADMIN' AND auth_user.status='INACTIVE'
                  AND auth_user.modified_by='devicetrust-secure-bootstrap'
                """,username,encoder.encode(password));
            db.audit(null,"OPERATOR_BOOTSTRAP",username,username);
            return true;
        });
    }
}
