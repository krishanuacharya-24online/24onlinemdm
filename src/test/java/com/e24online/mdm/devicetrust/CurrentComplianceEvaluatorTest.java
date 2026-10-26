package com.e24online.mdm.devicetrust;

import org.junit.jupiter.api.Test;
import java.time.Instant;
import java.util.*;
import static com.e24online.mdm.devicetrust.TrustContracts.*;
import static org.junit.jupiter.api.Assertions.*;

class CurrentComplianceEvaluatorTest {
    final CurrentComplianceEvaluator evaluator=new CurrentComplianceEvaluator();
    final Instant now=Instant.parse("2026-10-26T12:00:00Z");
    final CheckRule firewall=new CheckRule("FIREWALL",100,true,true,Set.of(Platform.WINDOWS),"Enable your firewall.");
    final Policy policy=new Policy(1,80,600,List.of(firewall));
    Assessment snapshot(Outcome outcome) { return new Assessment(UUID.randomUUID(),"device",1,now,List.of(new Evidence("FIREWALL",outcome))); }
    @Test void failedHistoryNeverAccumulatesAndRemediationRestores100() {
        for(int i=0;i<10;i++) assertEquals(0,evaluator.evaluate(policy,Platform.WINDOWS,snapshot(Outcome.FAIL),now).score());
        assertEquals(100,evaluator.evaluate(policy,Platform.WINDOWS,snapshot(Outcome.PASS),now).score());
    }
    @Test void mandatoryFailureOverridesThresholdEvenWithoutPenalty() {
        var p=new Policy(1,0,600,List.of(new CheckRule("FIREWALL",0,true,true,Set.of(Platform.WINDOWS),"Enable")));
        assertEquals(Status.NON_COMPLIANT,evaluator.evaluate(p,Platform.WINDOWS,snapshot(Outcome.FAIL),now).status());
    }
    @Test void missingUnsupportedAndUnknownNeverPass() {
        for(Outcome outcome:List.of(Outcome.UNKNOWN,Outcome.NOT_SUPPORTED)) {
            var result=evaluator.evaluate(policy,Platform.WINDOWS,snapshot(outcome),now);
            assertEquals(Status.UNKNOWN,result.status()); assertNull(result.score());
        }
        assertEquals(Status.UNKNOWN,evaluator.evaluate(policy,Platform.WINDOWS,new Assessment(UUID.randomUUID(),"d",1,now,List.of()),now).status());
    }
    @Test void applicabilityIsServerOwnedAndEmptyPolicyIsUnknown() {
        assertEquals(Status.UNKNOWN,evaluator.evaluate(policy,Platform.IOS,snapshot(Outcome.PASS),now).status());
        assertEquals(Status.UNKNOWN,evaluator.evaluate(new Policy(1,80,600,List.of()),Platform.WINDOWS,snapshot(Outcome.PASS),now).status());
    }
    @Test void duplicateEvenMatchingEvidenceIsRejected() {
        var a=new Assessment(UUID.randomUUID(),"d",1,now,List.of(new Evidence("FIREWALL",Outcome.FAIL),new Evidence("FIREWALL",Outcome.PASS)));
        assertThrows(IllegalArgumentException.class,() -> evaluator.evaluate(policy,Platform.WINDOWS,a,now));
    }
    @Test void expiresAtBoundaryAndRejectsFutureEvidence() {
        assertEquals(Status.UNKNOWN,evaluator.evaluate(policy,Platform.WINDOWS,snapshot(Outcome.PASS),now.plusSeconds(600)).status());
        assertEquals(Status.UNKNOWN,evaluator.evaluate(policy,Platform.WINDOWS,snapshot(Outcome.PASS),now.minusSeconds(31)).status());
    }
    @Test void policyVersionRequiresReassessment() {
        assertEquals(Status.UNKNOWN,evaluator.evaluate(new Policy(2,80,600,List.of(firewall)),Platform.WINDOWS,snapshot(Outcome.PASS),now).status());
    }
}
