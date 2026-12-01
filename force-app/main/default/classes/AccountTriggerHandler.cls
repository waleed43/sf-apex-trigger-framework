/**
 * Example handler.
 *  - before insert/update: normalise Website (trim, lower case, no scheme or trailing slash)
 *  - after update: when Rating changes to Hot, create one follow-up Task for the owner
 */
public inherited sharing class AccountTriggerHandler extends TriggerHandler {
    protected override void beforeInsert(List<SObject> newRecords) {
        normaliseWebsites((List<Account>) newRecords);
    }

    protected override void beforeUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
        List<Account> changed = new List<Account>();
        for (SObject record : newMap.values()) {
            Account a = (Account) record;
            if (isChanged(a, Account.Website)) {
                changed.add(a);
            }
        }
        normaliseWebsites(changed);
    }

    protected override void afterUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
        List<Account> becameHot = new List<Account>();
        for (SObject record : newMap.values()) {
            Account a = (Account) record;
            if (a.Rating == 'Hot' && isChanged(a, Account.Rating)) {
                becameHot.add(a);
            }
        }
        if (becameHot.isEmpty()) {
            return;
        }
        UnitOfWork uow = new UnitOfWork(new List<SObjectType>{ Task.SObjectType });
        for (Account a : (List<Account>) firstTimeOnly(becameHot)) {
            uow.registerNew(
                new Task(
                    Subject = 'Follow up: account rated Hot',
                    WhatId = a.Id,
                    OwnerId = a.OwnerId,
                    ActivityDate = Date.today().addDays(2),
                    Priority = 'High',
                    Status = 'Not Started'
                )
            );
        }
        uow.commitWork();
    }

    @TestVisible
    private static String normaliseWebsite(String url) {
        if (String.isBlank(url)) {
            return url;
        }
        String result = url.trim().toLowerCase();
        result = result.removeStart('https://').removeStart('http://');
        return result.removeEnd('/');
    }

    private static void normaliseWebsites(List<Account> accounts) {
        for (Account a : accounts) {
            a.Website = normaliseWebsite(a.Website);
        }
    }
}
