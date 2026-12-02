/**
 * Example handler.
 *  - before insert/update: Amount cannot be negative
 *  - before update: a Closed Won opportunity cannot be reopened
 *  - after insert/update: when an opportunity becomes Closed Won, mark the Account as a customer
 *    and create a kick-off Task, all in one UnitOfWork (one DML per object type).
 */
public inherited sharing class OpportunityTriggerHandler extends TriggerHandler {
    public static final String WON = 'Closed Won';
    public static final String CUSTOMER_TYPE = 'Customer - Direct';

    protected override void beforeInsert(List<SObject> newRecords) {
        validateAmounts((List<Opportunity>) newRecords);
    }

    protected override void beforeUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
        List<Opportunity> opps = new List<Opportunity>();
        for (SObject record : newMap.values()) {
            opps.add((Opportunity) record);
        }
        validateAmounts(opps);
        for (Opportunity opp : opps) {
            Opportunity old = (Opportunity) oldMap.get(opp.Id);
            if (old.StageName == WON && opp.StageName != WON) {
                opp.StageName.addError('A Closed Won opportunity cannot be reopened.');
            }
        }
    }

    protected override void afterInsert(Map<Id, SObject> newMap) {
        List<Opportunity> opps = new List<Opportunity>();
        for (SObject record : newMap.values()) {
            opps.add((Opportunity) record);
        }
        handleWon(opps);
    }

    protected override void afterUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
        List<Opportunity> wonNow = new List<Opportunity>();
        for (SObject record : newMap.values()) {
            Opportunity opp = (Opportunity) record;
            if (isChanged(opp, Opportunity.StageName)) {
                wonNow.add(opp);
            }
        }
        handleWon(wonNow);
    }

    private void handleWon(List<Opportunity> candidates) {
        List<Opportunity> wonOpps = new List<Opportunity>();
        for (Opportunity opp : candidates) {
            if (opp.StageName == WON) {
                wonOpps.add(opp);
            }
        }
        wonOpps = (List<Opportunity>) firstTimeOnly(wonOpps);
        if (wonOpps.isEmpty()) {
            return;
        }

        UnitOfWork uow = new UnitOfWork(new List<SObjectType>{ Account.SObjectType, Task.SObjectType });
        for (Opportunity opp : wonOpps) {
            if (opp.AccountId != null) {
                // registering the same Account twice merges into one update
                uow.registerDirty(new Account(Id = opp.AccountId, Type = CUSTOMER_TYPE));
            }
            uow.registerNew(
                new Task(
                    Subject = 'Kick-off call: ' + opp.Name,
                    WhatId = opp.Id,
                    OwnerId = opp.OwnerId,
                    ActivityDate = Date.today().addDays(3),
                    Status = 'Not Started'
                )
            );
        }
        uow.commitWork();
    }

    private static void validateAmounts(List<Opportunity> opps) {
        for (Opportunity opp : opps) {
            if (opp.Amount != null && opp.Amount < 0) {
                opp.Amount.addError('Amount cannot be negative.');
            }
        }
    }
}
