@IsTest
private class OpportunityTriggerHandlerTest {
    @IsTest
    static void closedWonMarksCustomerAndCreatesKickOffTask() {
        Account acc = TestDataFactory.createAccount(new Map<SObjectField, Object>{ Account.Type => 'Prospect' });
        List<Opportunity> opps = TestDataFactory.createOpportunities(new List<Account>{ acc }, 2, null, true);

        Test.startTest();
        for (Opportunity o : opps) {
            o.StageName = OpportunityTriggerHandler.WON;
        }
        update opps;
        Test.stopTest();

        Assert.areEqual(OpportunityTriggerHandler.CUSTOMER_TYPE, [SELECT Type FROM Account WHERE Id = :acc.Id].Type);
        Assert.areEqual(2, [SELECT COUNT() FROM Task WHERE WhatId IN :opps AND Subject LIKE 'Kick-off call%']);
    }

    @IsTest
    static void insertedAsWonAlsoTriggers() {
        Account acc = TestDataFactory.createAccount(null);
        List<Opportunity> opps = TestDataFactory.createOpportunities(
            new List<Account>{ acc },
            1,
            new Map<SObjectField, Object>{ Opportunity.StageName => OpportunityTriggerHandler.WON },
            true
        );
        Assert.areEqual(OpportunityTriggerHandler.CUSTOMER_TYPE, [SELECT Type FROM Account WHERE Id = :acc.Id].Type);
        Assert.areEqual(1, [SELECT COUNT() FROM Task WHERE WhatId = :opps[0].Id]);
    }

    @IsTest
    static void closedWonCannotBeReopened() {
        Account acc = TestDataFactory.createAccount(null);
        Opportunity opp = TestDataFactory.createOpportunities(
            new List<Account>{ acc },
            1,
            new Map<SObjectField, Object>{ Opportunity.StageName => OpportunityTriggerHandler.WON },
            true
        )[0];
        opp.StageName = 'Negotiation/Review';
        Database.SaveResult sr = Database.update(opp, false);
        Assert.isFalse(sr.isSuccess());
        Assert.isTrue(sr.getErrors()[0].getMessage().contains('cannot be reopened'));
    }

    @IsTest
    static void negativeAmountIsRejected() {
        Account acc = TestDataFactory.createAccount(null);
        List<Opportunity> opps = TestDataFactory.createOpportunities(
            new List<Account>{ acc },
            1,
            new Map<SObjectField, Object>{ Opportunity.Amount => -5 },
            false
        );
        Database.SaveResult sr = Database.insert(opps[0], false);
        Assert.isFalse(sr.isSuccess());

        Opportunity ok = TestDataFactory.createOpportunities(new List<Account>{ acc }, 1, null, true)[0];
        ok.Amount = -1;
        Assert.isFalse(Database.update(ok, false).isSuccess());
    }

    @IsTest
    static void bulkCloseOf200StaysWithinLimits() {
        List<Account> accounts = TestDataFactory.createAccounts(20, null, true);
        List<Opportunity> opps = TestDataFactory.createOpportunities(accounts, 10, null, true);

        Test.startTest();
        for (Opportunity o : opps) {
            o.StageName = OpportunityTriggerHandler.WON;
        }
        update opps;
        Integer dml = Limits.getDmlStatements();
        Test.stopTest();

        Assert.areEqual(200, [SELECT COUNT() FROM Task WHERE WhatId IN :opps]);
        Assert.areEqual(20, [SELECT COUNT() FROM Account WHERE Type = :OpportunityTriggerHandler.CUSTOMER_TYPE]);
        Assert.isTrue(dml <= 5, 'Unit of Work keeps DML low: ' + dml);
    }

    @IsTest
    static void factoryCreatesUsers() {
        User u = TestDataFactory.createUser('Standard User', false);
        Assert.isNull(u.Id);
        Assert.isTrue(u.Username.endsWith('.portfolio'));
    }
}
