package com.e24online.mdm.records.user;

public record LoginRequest(String username, String password) {
    @Override public String toString() { return "LoginRequest(redacted)"; }
}
