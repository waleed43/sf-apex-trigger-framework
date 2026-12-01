/**
 * Declarative switches for trigger handlers:
 *  - Trigger_Setting__mdt (DeveloperName = handler name, Is_Active__c) switches a handler off for everyone.
 *  - Trigger_Bypass__c (hierarchy custom setting) bypasses all or some handlers for a user or profile.
 */
public inherited sharing class TriggerSettings {
    /** Tests cannot insert custom metadata, so they can override the active flag here. */
    @TestVisible
    private static Map<String, Boolean> activeOverrides = new Map<String, Boolean>();

    public static Boolean isActive(String handlerName) {
        if (activeOverrides.containsKey(handlerName)) {
            return activeOverrides.get(handlerName);
        }
        Trigger_Setting__mdt setting = Trigger_Setting__mdt.getInstance(handlerName);
        // No record = active. Handlers are on unless someone explicitly switches them off.
        return setting == null || setting.Is_Active__c;
    }

    public static Boolean isBypassedForUser(String handlerName) {
        Trigger_Bypass__c bypass = Trigger_Bypass__c.getInstance();
        if (bypass == null) {
            return false;
        }
        if (bypass.Bypass_All__c) {
            return true;
        }
        if (String.isBlank(bypass.Bypassed_Handlers__c)) {
            return false;
        }
        for (String name : bypass.Bypassed_Handlers__c.split(',')) {
            if (name.trim().equalsIgnoreCase(handlerName)) {
                return true;
            }
        }
        return false;
    }
}
