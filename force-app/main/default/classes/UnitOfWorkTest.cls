@IsTest
private class UnitOfWorkTest {
    private static UnitOfWork newUow() {
        return new UnitOfWork(new List<SObjectType>{ Account.SObjectType, Contact.SObjectType });
    }

    @IsTest
    static void insertsParentsBeforeChildrenAndResolvesIds() {
        UnitOfWork uow = newUow();
        Account acc = new Account(Name = 'Parent');
        Contact c1 = new Contact(LastName = 'One');
        Contact c2 = new Contact(LastName = 'Two');
        uow.registerNew(c1, Contact.AccountId, acc); // registered before its parent on purpose
        uow.registerNew(acc);
        uow.registerNew(c2, Contact.AccountId, acc);
        Assert.isTrue(uow.hasWork());

        uow.commitWork();

        Assert.isNotNull(acc.Id);
        Assert.areEqual(2, [SELECT COUNT() FROM Contact WHERE AccountId = :acc.Id]);
        Assert.areEqual(2, uow.dmlStatements, 'One insert per SObject type');
    }

    @IsTest
    static void mergesDirtyRegistrationsIntoOneUpdate() {
        Account acc = TestDataFactory.createAccount(null);
        UnitOfWork uow = newUow();
        uow.registerDirty(new Account(Id = acc.Id, Phone = '111'));
        uow.registerDirty(new Account(Id = acc.Id, Website = 'example.com'));
        uow.commitWork();

        Account result = [SELECT Phone, Website FROM Account WHERE Id = :acc.Id];
        Assert.areEqual('111', result.Phone);
        Assert.areEqual('example.com', result.Website);
        Assert.areEqual(1, uow.dmlStatements);
    }

    @IsTest
    static void deletesChildrenBeforeParents() {
        Account acc = TestDataFactory.createAccount(null);
        Contact c = new Contact(LastName = 'Child', AccountId = acc.Id);
        insert c;

        UnitOfWork uow = newUow();
        uow.registerDeleted(acc);
        uow.registerDeleted(c);
        uow.commitWork();

        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Id = :acc.Id]);
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE Id = :c.Id]);
    }

    @IsTest
    static void rollsBackEverythingOnFailure() {
        UnitOfWork uow = newUow();
        uow.registerNew(new Account(Name = 'Should not survive'));
        uow.registerNew(new Contact()); // LastName is required -> DML fails
        try {
            uow.commitWork();
            Assert.fail('Expected DmlException');
        } catch (DmlException e) {
            Assert.isNotNull(e.getMessage());
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Name = 'Should not survive']);
    }

    @IsTest
    static void parentMustBeCommittedFirst() {
        UnitOfWork uow = new UnitOfWork(new List<SObjectType>{ Contact.SObjectType, Account.SObjectType });
        uow.registerNew(new Contact(LastName = 'Orphan'), Contact.AccountId, new Account(Name = 'Later'));
        try {
            uow.commitWork();
            Assert.fail('Expected UnitOfWorkException');
        } catch (UnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('must come before'));
        }
    }

    @IsTest
    static void guardsAgainstMisuse() {
        UnitOfWork uow = newUow();
        Account withId = TestDataFactory.createAccount(null);
        List<String> errors = new List<String>();
        try {
            uow.registerNew(withId);
        } catch (UnitOfWork.UnitOfWorkException e) {
            errors.add(e.getMessage());
        }
        try {
            uow.registerDirty(new Account(Name = 'No Id'));
        } catch (UnitOfWork.UnitOfWorkException e) {
            errors.add(e.getMessage());
        }
        try {
            uow.registerDeleted(new Account(Name = 'No Id'));
        } catch (UnitOfWork.UnitOfWorkException e) {
            errors.add(e.getMessage());
        }
        try {
            uow.registerNew(new Lead(LastName = 'X', Company = 'Y'));
        } catch (UnitOfWork.UnitOfWorkException e) {
            errors.add(e.getMessage());
        }
        Assert.areEqual(4, errors.size(), String.join(errors, ' | '));
        Assert.isTrue(errors[3].contains('not registered'));

        Assert.isFalse(uow.hasWork());
        uow.commitWork(); // nothing to do, no DML
        Assert.areEqual(0, uow.dmlStatements);
    }
}
