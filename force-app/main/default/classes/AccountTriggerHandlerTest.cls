@IsTest
private class AccountTriggerHandlerTest {
    @IsTest
    static void normalisesWebsiteOnInsertAndUpdate() {
        Account acc = TestDataFactory.createAccount(
            new Map<SObjectField, Object>{ Account.Website => '  HTTPS://Example.COM/ ' }
        );
        Assert.areEqual('example.com', [SELECT Website FROM Account WHERE Id = :acc.Id].Website);

        acc.Website = 'http://Another.org/';
        update acc;
        Assert.areEqual('another.org', [SELECT Website FROM Account WHERE Id = :acc.Id].Website);
    }

    @IsTest
    static void normaliseHelper() {
        Assert.isNull(AccountTriggerHandler.normaliseWebsite(null));
        Assert.areEqual('', AccountTriggerHandler.normaliseWebsite(''));
        Assert.areEqual('acme.io/path', AccountTriggerHandler.normaliseWebsite('https://ACME.io/path/'));
    }

    @IsTest
    static void hotRatingCreatesOneFollowUpTask() {
        List<Account> accounts = TestDataFactory.createAccounts(
            3,
            new Map<SObjectField, Object>{ Account.Rating => 'Warm' },
            true
        );
        for (Account a : accounts) {
            a.Rating = 'Hot';
        }
        Test.startTest();
        update accounts;
        update accounts; // saving again must not create duplicate tasks
        Test.stopTest();

        Assert.areEqual(3, [SELECT COUNT() FROM Task WHERE WhatId IN :accounts AND Subject LIKE 'Follow up%']);
    }

    @IsTest
    static void codeBypassSkipsHandler() {
        TriggerHandler.bypass('AccountTriggerHandler');
        Account acc = TestDataFactory.createAccount(
            new Map<SObjectField, Object>{ Account.Website => 'HTTPS://Skip.com/' }
        );
        TriggerHandler.clearBypass('AccountTriggerHandler');
        Assert.areEqual('HTTPS://Skip.com/', [SELECT Website FROM Account WHERE Id = :acc.Id].Website);
    }

    @IsTest
    static void userBypassSkipsHandler() {
        insert new Trigger_Bypass__c(SetupOwnerId = UserInfo.getUserId(), Bypass_All__c = true);
        Account acc = TestDataFactory.createAccount(
            new Map<SObjectField, Object>{ Account.Website => 'HTTP://Migrated.com' }
        );
        Assert.areEqual('HTTP://Migrated.com', [SELECT Website FROM Account WHERE Id = :acc.Id].Website);
    }

    @IsTest
    static void deleteAndUndeleteRunThroughFramework() {
        Account acc = TestDataFactory.createAccount(null);
        delete acc;
        undelete acc;
        Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :acc.Id]);
    }
}
