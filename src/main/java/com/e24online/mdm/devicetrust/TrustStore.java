package com.e24online.mdm.devicetrust;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import tools.jackson.databind.ObjectMapper;
import java.util.*;
import java.util.function.Supplier;
import java.sql.Timestamp;

@Component
public class TrustStore {
    public final JdbcTemplate jdbc;
    public final ObjectMapper json;
    private final TransactionTemplate tx;
    public TrustStore(JdbcTemplate jdbc, ObjectMapper json, TransactionTemplate tx) {
        this.jdbc=jdbc; this.json=json; this.tx=tx;
    }
    public <T> T transaction(Supplier<T> work) { return Objects.requireNonNull(tx.execute(_ -> work.get())); }
    public Map<String,Object> one(String sql, Object... args) {
        List<Map<String,Object>> rows=jdbc.queryForList(sql,args);
        if (rows.isEmpty()) throw error(HttpStatus.NOT_FOUND,"NOT_FOUND");
        return rows.getFirst();
    }
    public List<Map<String,Object>> rows(String sql,Object... args) {
        var rows=jdbc.queryForList(sql,args);
        rows.forEach(row -> row.replaceAll((k,v) -> v instanceof Timestamp time?time.toInstant():v));
        return rows;
    }
    public void audit(String tenant, String event, String actor, String entity) {
        jdbc.update("INSERT INTO devicetrust_audit(tenant_id,event_type,actor,entity_id) VALUES (?,?,?,?)",tenant,event,actor,entity);
    }
    public static ResponseStatusException error(HttpStatus status, String code) { return new ResponseStatusException(status,code); }
}
