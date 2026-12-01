/**
 * Snapshot of the trigger context variables. Handlers read from this instead of the
 * static Trigger class, which lets unit tests drive a handler without any DML.
 */
public inherited sharing class TriggerContext {
    public System.TriggerOperation operation { get; private set; }
    public List<SObject> newList { get; private set; }
    public List<SObject> oldList { get; private set; }
    public Map<Id, SObject> newMap { get; private set; }
    public Map<Id, SObject> oldMap { get; private set; }
    public Boolean isExecuting { get; private set; }

    private TriggerContext() {
    }

    /** Context of the currently running trigger. */
    public static TriggerContext fromTrigger() {
        TriggerContext ctx = new TriggerContext();
        ctx.isExecuting = Trigger.isExecuting;
        if (Trigger.isExecuting) {
            ctx.operation = Trigger.operationType;
            ctx.newList = Trigger.new;
            ctx.oldList = Trigger.old;
            ctx.newMap = Trigger.newMap;
            ctx.oldMap = Trigger.oldMap;
        }
        return ctx;
    }

    /** Fake context for unit tests. Maps are built from the lists for records that have an Id. */
    @TestVisible
    private static TriggerContext forTest(
        System.TriggerOperation operation,
        List<SObject> newList,
        List<SObject> oldList
    ) {
        TriggerContext ctx = new TriggerContext();
        ctx.isExecuting = true;
        ctx.operation = operation;
        ctx.newList = newList;
        ctx.oldList = oldList;
        ctx.newMap = toMap(newList);
        ctx.oldMap = toMap(oldList);
        return ctx;
    }

    private static Map<Id, SObject> toMap(List<SObject> records) {
        if (records == null) {
            return null;
        }
        Map<Id, SObject> result = new Map<Id, SObject>();
        for (SObject r : records) {
            if (r.Id != null) {
                result.put(r.Id, r);
            }
        }
        return result;
    }
}
