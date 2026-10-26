package com.e24online.mdm.devicetrust;

import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.jdbc.core.JdbcTemplate;
import java.util.UUID;
import static org.junit.jupiter.api.Assertions.*;

/** Uses unique schemas in an explicitly supplied disposable PostgreSQL database; no clean or drop. */
@EnabledIfEnvironmentVariable(named="DEVICETRUST_TEST_DATABASE_URL", matches=".+")
class MigrationUpgradeTest {
    @Test void freshAndV028UpgradePreserveHistoricalRecordsAndValidateChecksums() {
        var source=new DriverManagerDataSource(System.getenv("DEVICETRUST_TEST_DATABASE_URL"),
            System.getenv().getOrDefault("DEVICETRUST_TEST_DATABASE_USER","devicetrust_test"),"");
        String schema="dt_upgrade_"+UUID.randomUUID().toString().replace("-","");
        Flyway.configure().dataSource(source).schemas(schema).defaultSchema(schema).target("28").load().migrate();
        var jdbc=new JdbcTemplate(source);
        jdbc.execute("INSERT INTO "+schema+".tenant_master(tenant_id,name) VALUES ('historical-tenant','Existing installation')");
        var upgraded=Flyway.configure().dataSource(source).schemas(schema).defaultSchema(schema).load();
        upgraded.migrate(); upgraded.validate();
        assertEquals(1,jdbc.queryForObject("SELECT count(*) FROM "+schema+".tenant_master WHERE tenant_id='historical-tenant'",Integer.class));
        assertEquals(0,jdbc.queryForObject("SELECT count(*) FROM "+schema+".devicetrust_device_binding",Integer.class));
        assertEquals("INACTIVE",jdbc.queryForObject("SELECT status FROM "+schema+".auth_user WHERE username='admin'",String.class));
        assertEquals(0,upgraded.migrate().migrationsExecuted);
        String fresh="dt_fresh_"+UUID.randomUUID().toString().replace("-","");
        var freshInstall=Flyway.configure().dataSource(source).schemas(fresh).defaultSchema(fresh).load();
        freshInstall.migrate(); freshInstall.validate();
        assertEquals(upgraded.info().applied().length,freshInstall.info().applied().length);
    }
}
