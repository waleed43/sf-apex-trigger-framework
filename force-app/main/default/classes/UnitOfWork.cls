/**
 * A small Unit of Work: collect inserts, updates and deletes while processing,
 * then commit them in dependency order with one DML statement per SObject type,
 * inside a savepoint. Parent Ids are resolved for records registered with a relationship.
 *
 *   UnitOfWork uow = new UnitOfWork(new List<SObjectType>{ Account.SObjectType, Contact.SObjectType });
 *   Account a = new Account(Name = 'Acme');
 *   uow.registerNew(a);
 *   uow.registerNew(new Contact(LastName = 'Smith'), Contact.AccountId, a);
 *   uow.commitWork();
 */
public inherited sharing class UnitOfWork {
    public class UnitOfWorkException extends Exception {
    }

    private class Relationship {
        SObject record;
        SObjectField field;
        SObject parent;
        Relationship(SObject record, SObjectField field, SObject parent) {
            this.record = record;
            this.field = field;
            this.parent = parent;
        }
    }

    private final List<SObjectType> order;
    private final Map<SObjectType, List<SObject>> newRecords = new Map<SObjectType, List<SObject>>();
    private final Map<SObjectType, Map<Id, SObject>> dirtyRecords = new Map<SObjectType, Map<Id, SObject>>();
    private final Map<SObjectType, Map<Id, SObject>> deletedRecords = new Map<SObjectType, Map<Id, SObject>>();
    private final List<Relationship> relationships = new List<Relationship>();

    @TestVisible
    private Integer dmlStatements = 0;

    /** @param order parents first: inserts and updates follow this order, deletes run in reverse. */
    public UnitOfWork(List<SObjectType> order) {
        this.order = order;
        for (SObjectType t : order) {
            newRecords.put(t, new List<SObject>());
            dirtyRecords.put(t, new Map<Id, SObject>());
            deletedRecords.put(t, new Map<Id, SObject>());
        }
    }

    public void registerNew(SObject record) {
        if (record.Id != null) {
            throw new UnitOfWorkException('registerNew expects a record without an Id.');
        }
        newRecords.get(typeOf(record)).add(record);
    }

    public void registerNew(SObject record, SObjectField relationshipField, SObject parent) {
        registerNew(record);
        relationships.add(new Relationship(record, relationshipField, parent));
    }

    /** Registering the same record twice merges the populated fields into one update. */
    public void registerDirty(SObject record) {
        if (record.Id == null) {
            throw new UnitOfWorkException('registerDirty expects a record with an Id.');
        }
        Map<Id, SObject> byId = dirtyRecords.get(typeOf(record));
        if (!byId.containsKey(record.Id)) {
            byId.put(record.Id, record);
            return;
        }
        SObject existing = byId.get(record.Id);
        for (String fieldName : record.getPopulatedFieldsAsMap().keySet()) {
            existing.put(fieldName, record.get(fieldName));
        }
    }

    public void registerDeleted(SObject record) {
        if (record.Id == null) {
            throw new UnitOfWorkException('registerDeleted expects a record with an Id.');
        }
        deletedRecords.get(typeOf(record)).put(record.Id, record);
    }

    public Boolean hasWork() {
        for (SObjectType t : order) {
            if (!newRecords.get(t).isEmpty() || !dirtyRecords.get(t).isEmpty() || !deletedRecords.get(t).isEmpty()) {
                return true;
            }
        }
        return false;
    }

    /** Commits everything or nothing. */
    public void commitWork() {
        if (!hasWork()) {
            return;
        }
        Savepoint sp = Database.setSavepoint();
        try {
            for (SObjectType t : order) {
                List<SObject> inserts = newRecords.get(t);
                if (!inserts.isEmpty()) {
                    resolveRelationships(t);
                    insert inserts;
                    dmlStatements++;
                }
            }
            for (SObjectType t : order) {
                Map<Id, SObject> updates = dirtyRecords.get(t);
                if (!updates.isEmpty()) {
                    update updates.values();
                    dmlStatements++;
                }
            }
            for (Integer i = order.size() - 1; i >= 0; i--) {
                Map<Id, SObject> deletes = deletedRecords.get(order[i]);
                if (!deletes.isEmpty()) {
                    delete deletes.values();
                    dmlStatements++;
                }
            }
        } catch (Exception e) {
            Database.rollback(sp);
            throw e;
        }
    }

    private void resolveRelationships(SObjectType childType) {
        for (Relationship r : relationships) {
            if (r.record.getSObjectType() == childType) {
                if (r.parent.Id == null) {
                    throw new UnitOfWorkException(
                        'Parent ' +
                            r.parent.getSObjectType() +
                            ' must come before ' +
                            childType +
                            ' in the commit order.'
                    );
                }
                r.record.put(r.field, r.parent.Id);
            }
        }
    }

    private SObjectType typeOf(SObject record) {
        SObjectType t = record.getSObjectType();
        if (!newRecords.containsKey(t)) {
            throw new UnitOfWorkException(t + ' is not registered with this UnitOfWork.');
        }
        return t;
    }
}
