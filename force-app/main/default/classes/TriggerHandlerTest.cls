@IsTest
private class TriggerHandlerTest {
    /** Records which handler method ran. */
    private class RecordingHandler extends TriggerHandler {
        public List<String> calls = new List<String>();
        public Integer firstTimeCount;

        public override String getHandlerName() {
            return 'RecordingHandler';
        }

        protected override void beforeInsert(List<SObject> newRecords) {
            calls.add('beforeInsert:' + newRecords.size());
        }
        protected override void beforeUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
            calls.add('beforeUpdate:' + newMap.size() + ':' + oldMap.size());
        }
        protected override void beforeDelete(Map<Id, SObject> oldMap) {
            calls.add('beforeDelete:' + oldMap.size());
        }
        protected override void afterInsert(Map<Id, SObject> newMap) {
            calls.add('afterInsert:' + newMap.size());
        }
        protected override void afterUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
            calls.add('afterUpdate');
            firstTimeCount = firstTimeOnly(newMap.values()).size();
        }
        protected override void afterDelete(Map<Id, SObject> oldMap) {
            calls.add('afterDelete');
        }
        protected override void afterUndelete(Map<Id, SObject> newMap) {
            calls.add('afterUndelete');
        }
    }

    /** Uses every default (no-op) implementation. */
    private class EmptyHandler extends TriggerHandler {
        public override String getHandlerName() {
            return 'EmptyHandler';
        }
    }

    /** withContext is private (@TestVisible) on the base class, so call it through a base-class reference. */
    private static TriggerHandler withContext(TriggerHandler h, TriggerContext ctx) {
        h.withContext(ctx);
        return h;
    }

    private static Account fakeAccount(String name) {
        Account a = new Account(Name = name);
        a.Id = TestUtil.fakeId(Account.SObjectType);
        return a;
    }

    private static RecordingHandler runWith(System.TriggerOperation op, List<SObject> newList, List<SObject> oldList) {
        RecordingHandler h = new RecordingHandler();
        withContext(h, TriggerContext.forTest(op, newList, oldList));
        h.run();
        return h;
    }

    @IsTest
    static void dispatchesEveryOperation() {
        Account a = fakeAccount('A');
        List<Account> one = new List<Account>{ a };
        Assert.areEqual(
            'beforeInsert:1',
            runWith(System.TriggerOperation.BEFORE_INSERT, new List<Account>{ new Account(Name = 'x') }, null).calls[0]
        );
        Assert.areEqual('beforeUpdate:1:1', runWith(System.TriggerOperation.BEFORE_UPDATE, one, one).calls[0]);
        Assert.areEqual('beforeDelete:1', runWith(System.TriggerOperation.BEFORE_DELETE, null, one).calls[0]);
        Assert.areEqual('afterInsert:1', runWith(System.TriggerOperation.AFTER_INSERT, one, null).calls[0]);
        Assert.areEqual('afterUpdate', runWith(System.TriggerOperation.AFTER_UPDATE, one, one).calls[0]);
        Assert.areEqual('afterDelete', runWith(System.TriggerOperation.AFTER_DELETE, null, one).calls[0]);
        Assert.areEqual('afterUndelete', runWith(System.TriggerOperation.AFTER_UNDELETE, one, null).calls[0]);
    }

    @IsTest
    static void defaultMethodsAreNoOps() {
        Account a = fakeAccount('A');
        List<Account> one = new List<Account>{ a };
        for (System.TriggerOperation op : System.TriggerOperation.values()) {
            EmptyHandler h = new EmptyHandler();
            withContext(h, TriggerContext.forTest(op, one, one));
            h.run();
        }
        Assert.areEqual('EmptyHandler', new EmptyHandler().getHandlerName());
    }

    @IsTest
    static void handlerNameIsTheClassName() {
        Assert.areEqual('AccountTriggerHandler', new AccountTriggerHandler().getHandlerName());
        Assert.areEqual('OpportunityTriggerHandler', new OpportunityTriggerHandler().getHandlerName());
    }

    @IsTest
    static void runOutsideTriggerThrows() {
        try {
            new RecordingHandler().run();
            Assert.fail('Expected TriggerHandlerException');
        } catch (TriggerHandler.TriggerHandlerException e) {
            Assert.isTrue(e.getMessage().contains('must be called from a trigger'));
        }
    }

    @IsTest
    static void codeBypass() {
        TriggerHandler.bypass('RecordingHandler');
        Assert.isTrue(TriggerHandler.isBypassed('RecordingHandler'));
        Assert.isTrue(
            runWith(System.TriggerOperation.AFTER_INSERT, new List<Account>{ fakeAccount('A') }, null).calls.isEmpty()
        );

        TriggerHandler.clearBypass('RecordingHandler');
        Assert.isFalse(TriggerHandler.isBypassed('RecordingHandler'));
        Assert.areEqual(
            1,
            runWith(System.TriggerOperation.AFTER_INSERT, new List<Account>{ fakeAccount('A') }, null).calls.size()
        );
    }

    @IsTest
    static void bypassAll() {
        TriggerHandler.bypassAllHandlers();
        Assert.isTrue(TriggerHandler.isBypassed('Anything'));
        Assert.isTrue(
            runWith(System.TriggerOperation.AFTER_INSERT, new List<Account>{ fakeAccount('A') }, null).calls.isEmpty()
        );
        TriggerHandler.clearAllBypasses();
        Assert.isFalse(TriggerHandler.isBypassed('Anything'));
    }

    @IsTest
    static void customMetadataSwitchesHandlerOff() {
        TriggerSettings.activeOverrides.put('RecordingHandler', false);
        Assert.isTrue(
            runWith(System.TriggerOperation.AFTER_INSERT, new List<Account>{ fakeAccount('A') }, null).calls.isEmpty()
        );
        TriggerSettings.activeOverrides.put('RecordingHandler', true);
        Assert.areEqual(
            1,
            runWith(System.TriggerOperation.AFTER_INSERT, new List<Account>{ fakeAccount('A') }, null).calls.size()
        );
    }

    @IsTest
    static void deployedMetadataRecordsAreActive() {
        Assert.isTrue(TriggerSettings.isActive('AccountTriggerHandler'));
        Assert.isTrue(TriggerSettings.isActive('OpportunityTriggerHandler'));
        Assert.isTrue(TriggerSettings.isActive('HandlerWithoutRecord'), 'No record means active');
    }

    @IsTest
    static void userBypassViaCustomSetting() {
        Assert.isFalse(TriggerSettings.isBypassedForUser('RecordingHandler'));

        Trigger_Bypass__c setting = new Trigger_Bypass__c(
            SetupOwnerId = UserInfo.getUserId(),
            Bypassed_Handlers__c = 'OtherHandler, recordinghandler'
        );
        insert setting;
        Assert.isTrue(TriggerSettings.isBypassedForUser('RecordingHandler'), 'Names are trimmed and case-insensitive');
        Assert.isFalse(TriggerSettings.isBypassedForUser('ThirdHandler'));
        Assert.isTrue(
            runWith(System.TriggerOperation.AFTER_INSERT, new List<Account>{ fakeAccount('A') }, null).calls.isEmpty()
        );

        setting.Bypassed_Handlers__c = null;
        setting.Bypass_All__c = true;
        update setting;
        Assert.isTrue(TriggerSettings.isBypassedForUser('ThirdHandler'));

        setting.Bypass_All__c = false;
        update setting;
        Assert.isFalse(TriggerSettings.isBypassedForUser('ThirdHandler'));
    }

    @IsTest
    static void maxLoopCountStopsRecursion() {
        TriggerContext ctx = TriggerContext.forTest(
            System.TriggerOperation.AFTER_UPDATE,
            new List<Account>{ fakeAccount('A') },
            new List<Account>{ fakeAccount('A') }
        );
        for (Integer i = 0; i < 2; i++) {
            RecordingHandler h = new RecordingHandler();
            h.setMaxLoopCount(2);
            withContext(h, ctx);
            h.run();
        }
        RecordingHandler third = new RecordingHandler();
        third.setMaxLoopCount(2);
        withContext(third, ctx);
        try {
            third.run();
            Assert.fail('Expected TriggerHandlerException');
        } catch (TriggerHandler.TriggerHandlerException e) {
            Assert.isTrue(e.getMessage().contains('Maximum loop count of 2'), e.getMessage());
        }

        TriggerHandler.resetRecursionState();
        third.run(); // counter was reset
    }

    @IsTest
    static void firstTimeOnlyFiltersAlreadyProcessedRecords() {
        Account a = fakeAccount('A');
        Account b = fakeAccount('B');
        RecordingHandler first = runWith(
            System.TriggerOperation.AFTER_UPDATE,
            new List<Account>{ a },
            new List<Account>{ a }
        );
        Assert.areEqual(1, first.firstTimeCount);

        RecordingHandler second = runWith(
            System.TriggerOperation.AFTER_UPDATE,
            new List<Account>{ a, b },
            new List<Account>{ a, b }
        );
        Assert.areEqual(1, second.firstTimeCount, 'Only B is new');
    }

    @IsTest
    static void contextFromRealTrigger() {
        TriggerContext ctx = TriggerContext.fromTrigger();
        Assert.isFalse(ctx.isExecuting);
        Assert.isNull(ctx.operation);

        TriggerContext fake = TriggerContext.forTest(
            System.TriggerOperation.BEFORE_INSERT,
            new List<Account>{ new Account(Name = 'no id') },
            null
        );
        Assert.isTrue(fake.newMap.isEmpty(), 'Records without Id are not mapped');
        Assert.isNull(fake.oldMap);
    }
}
