/**
 * Base class for "one trigger per object" handlers.
 *
 *   trigger AccountTrigger on Account (before insert, ..., after undelete) {
 *       new AccountTriggerHandler().run();
 *   }
 *
 * Features
 *  - Dispatch by System.TriggerOperation to overridable methods
 *  - Bypass: in code (bypass/clearBypass), per handler via Trigger_Setting__mdt,
 *    per user/profile via Trigger_Bypass__c
 *  - Recursion control: optional max loop count per handler + operation, and
 *    "first time" record filtering per handler + operation
 */
public virtual inherited sharing class TriggerHandler {
    public class TriggerHandlerException extends Exception {
    }

    private static Set<String> bypassedHandlers = new Set<String>();
    private static Boolean bypassAll = false;
    private static Map<String, Integer> loopCounts = new Map<String, Integer>();
    private static Map<String, Set<Id>> processedIds = new Map<String, Set<Id>>();

    @TestVisible
    private TriggerContext context;
    private Integer maxLoopCount;
    private final String handlerName;

    public TriggerHandler() {
        // Resolve the name before the context (with all its records) is attached, so
        // String.valueOf(this) stays cheap.
        String s = String.valueOf(this);
        this.handlerName = s.substring(0, s.indexOf(':'));
        this.context = TriggerContext.fromTrigger();
    }

    /** Lets tests run a handler against a fake context. */
    @TestVisible
    private TriggerHandler withContext(TriggerContext ctx) {
        this.context = ctx;
        return this;
    }

    // ------------------------------------------------------------------ run

    public void run() {
        if (context == null || !context.isExecuting) {
            throw new TriggerHandlerException('TriggerHandler.run() must be called from a trigger.');
        }
        if (!shouldRun()) {
            return;
        }
        incrementLoopCount();

        switch on context.operation {
            when BEFORE_INSERT {
                beforeInsert(context.newList);
            }
            when BEFORE_UPDATE {
                beforeUpdate(context.newMap, context.oldMap);
            }
            when BEFORE_DELETE {
                beforeDelete(context.oldMap);
            }
            when AFTER_INSERT {
                afterInsert(context.newMap);
            }
            when AFTER_UPDATE {
                afterUpdate(context.newMap, context.oldMap);
            }
            when AFTER_DELETE {
                afterDelete(context.oldMap);
            }
            when AFTER_UNDELETE {
                afterUndelete(context.newMap);
            }
        }
    }

    // ------------------------------------------------------------- overrides

    protected virtual void beforeInsert(List<SObject> newRecords) {
    }
    protected virtual void beforeUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
    }
    protected virtual void beforeDelete(Map<Id, SObject> oldMap) {
    }
    protected virtual void afterInsert(Map<Id, SObject> newMap) {
    }
    protected virtual void afterUpdate(Map<Id, SObject> newMap, Map<Id, SObject> oldMap) {
    }
    protected virtual void afterDelete(Map<Id, SObject> oldMap) {
    }
    protected virtual void afterUndelete(Map<Id, SObject> newMap) {
    }

    /** Defaults to the concrete class name; override if you need a different key. */
    public virtual String getHandlerName() {
        return handlerName;
    }

    // ---------------------------------------------------------------- bypass

    public static void bypass(String handlerName) {
        bypassedHandlers.add(handlerName);
    }

    public static void clearBypass(String handlerName) {
        bypassedHandlers.remove(handlerName);
    }

    public static Boolean isBypassed(String handlerName) {
        return bypassAll || bypassedHandlers.contains(handlerName);
    }

    public static void bypassAllHandlers() {
        bypassAll = true;
    }

    public static void clearAllBypasses() {
        bypassAll = false;
        bypassedHandlers.clear();
    }

    private Boolean shouldRun() {
        String name = getHandlerName();
        return !isBypassed(name) && TriggerSettings.isActive(name) && !TriggerSettings.isBypassedForUser(name);
    }

    // ------------------------------------------------------------- recursion

    /** Throws if this handler runs the same operation more than maxLoopCount times in one transaction. */
    public void setMaxLoopCount(Integer max) {
        this.maxLoopCount = max;
    }

    private String loopKey() {
        return getHandlerName() + ':' + context.operation;
    }

    private void incrementLoopCount() {
        String key = loopKey();
        Integer count = loopCounts.containsKey(key) ? loopCounts.get(key) + 1 : 1;
        loopCounts.put(key, count);
        if (maxLoopCount != null && count > maxLoopCount) {
            throw new TriggerHandlerException(
                'Maximum loop count of ' + maxLoopCount + ' reached in ' + key + '. Check for recursive updates.'
            );
        }
    }

    /**
     * Returns only the records this handler has not processed yet for the current operation
     * (in this transaction) and marks them as processed. Use it for side effects that must
     * happen once per record even if the record is saved again by Flow, workflow or another trigger.
     */
    protected List<SObject> firstTimeOnly(List<SObject> records) {
        String key = loopKey();
        if (!processedIds.containsKey(key)) {
            processedIds.put(key, new Set<Id>());
        }
        Set<Id> seen = processedIds.get(key);
        // clone() keeps the concrete list type (e.g. List<Account>) so callers can cast the result
        List<SObject> result = records.clone();
        result.clear();
        for (SObject r : records) {
            if (r.Id == null || seen.add(r.Id)) {
                result.add(r);
            }
        }
        return result;
    }

    /** Clears recursion state (tests, or long-running batch transactions). */
    public static void resetRecursionState() {
        loopCounts.clear();
        processedIds.clear();
    }

    /** True when the field value differs between the new and old version of a record. */
    protected Boolean isChanged(SObject newRecord, SObjectField field) {
        if (context.oldMap == null || newRecord.Id == null || !context.oldMap.containsKey(newRecord.Id)) {
            return true;
        }
        return newRecord.get(field) != context.oldMap.get(newRecord.Id).get(field);
    }
}
