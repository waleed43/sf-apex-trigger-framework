@IsTest
public class TestUtil {
    private static Integer fakeIdCount = 0;

    /** A syntactically valid Id for the given type, for unit tests that never touch the database. */
    public static Id fakeId(SObjectType type) {
        String prefix = type.getDescribe().getKeyPrefix();
        String suffix = String.valueOf(++fakeIdCount);
        return Id.valueOf(prefix + '0'.repeat(12 - suffix.length()) + suffix);
    }
}
