/**
 * Builds valid test records with sensible defaults. Every method accepts field overrides
 * and a doInsert flag, so tests only state what matters to them.
 */
@IsTest
public class TestDataFactory {
    private static Integer counter = 0;

    private static Integer next() {
        return ++counter;
    }

    public static List<Account> createAccounts(Integer count, Map<SObjectField, Object> overrides, Boolean doInsert) {
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            accounts.add((Account) apply(new Account(Name = 'Test Account ' + next()), overrides));
        }
        if (doInsert) {
            insert accounts;
        }
        return accounts;
    }

    public static Account createAccount(Map<SObjectField, Object> overrides) {
        return createAccounts(1, overrides, true)[0];
    }

    public static List<Opportunity> createOpportunities(
        List<Account> accounts,
        Integer perAccount,
        Map<SObjectField, Object> overrides,
        Boolean doInsert
    ) {
        List<Opportunity> opps = new List<Opportunity>();
        for (Account a : accounts) {
            for (Integer i = 0; i < perAccount; i++) {
                Opportunity opp = new Opportunity(
                    Name = 'Test Opportunity ' + next(),
                    AccountId = a.Id,
                    StageName = 'Prospecting',
                    CloseDate = Date.today().addDays(30),
                    Amount = 1000
                );
                opps.add((Opportunity) apply(opp, overrides));
            }
        }
        if (doInsert) {
            insert opps;
        }
        return opps;
    }

    public static User createUser(String profileName, Boolean doInsert) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String unique = String.valueOf(next()) + String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User u = new User(
            Alias = 'tf' + String.valueOf(next()).right(4),
            Email = 'tf' + unique + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Factory',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = 'tf' + unique + '@example.com.portfolio'
        );
        if (doInsert) {
            insert u;
        }
        return u;
    }

    private static SObject apply(SObject record, Map<SObjectField, Object> overrides) {
        if (overrides != null) {
            for (SObjectField f : overrides.keySet()) {
                record.put(f, overrides.get(f));
            }
        }
        return record;
    }
}
