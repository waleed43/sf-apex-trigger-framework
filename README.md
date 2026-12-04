# Apex Trigger Framework

> **Portfolio project.** This is a demo build by Waleed Rafique. It is not client work and makes no claims about real-world results.

This is a small, dependency-free **trigger framework** for Salesforce. It gives you one trigger per object, a handler base class, three ways to **bypass** handlers, **recursion control**, a lightweight **Unit of Work**, and a **test data factory**. Two example handlers (Account and Opportunity) show the patterns in use.

## Demo video

[![Demo of sf-apex-trigger-framework](docs/demo/demo.gif)](docs/demo/demo.mp4)

Click the preview to open the full 60 s walkthrough with English voiceover ([`docs/demo/demo.mp4`](docs/demo/demo.mp4); [transcript](docs/demo/narration.md)), recorded in a Salesforce Developer Edition org with clearly fake "Demo" data. Closes a Demo opportunity as Won and shows the Task and Account Type update from `OpportunityTriggerHandler`, plus the website normalised by `AccountTriggerHandler`.

## The problem

As an org grows, objects collect several triggers with no guaranteed order. Logic gets copied between them, recursion bugs appear when a trigger updates a record that fires another trigger, and data migrations fail because there is no clean way to switch automation off. Tests end up inserting records just to reach one `if` statement.

## Features

| Area                          | What you get                                                                                                                                                                                                                                                                                                |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **One trigger per object**    | Each trigger is a single line: `new AccountTriggerHandler().run();`                                                                                                                                                                                                                                         |
| **Dispatch**                  | `TriggerHandler.run()` switches on `System.TriggerOperation` and calls `beforeInsert`, `beforeUpdate`, `beforeDelete`, `afterInsert`, `afterUpdate`, `afterDelete` or `afterUndelete`                                                                                                                       |
| **Bypass in code**            | `TriggerHandler.bypass('AccountTriggerHandler')` and `clearBypass`, `bypassAllHandlers()` and `clearAllBypasses()`, for example inside a service that must not re-fire automation                                                                                                                           |
| **Bypass by metadata**        | `Trigger_Setting__mdt`: untick **Is Active** on the record named after the handler to switch it off for everyone, with no deploy                                                                                                                                                                            |
| **Bypass by user or profile** | `Trigger_Bypass__c` hierarchy custom setting: **Bypass All** or a comma-separated **Bypassed Handlers** list, for example for an integration user during a migration                                                                                                                                        |
| **Recursion control**         | `setMaxLoopCount(n)` throws a clear error when a handler re-runs the same operation more than _n_ times. `firstTimeOnly(records)` returns only records not yet processed for this operation in the transaction, so side effects happen once per record. `isChanged(record, field)` is included as a helper. |
| **Unit of Work**              | `registerNew` (with parent relationships), `registerDirty` (merges repeated registrations of the same record), `registerDeleted`, then `commitWork()`. You get one DML per SObject type, in dependency order, inside a savepoint.                                                                           |
| **Testable context**          | Handlers read a `TriggerContext` instead of the static `Trigger` class, so unit tests can drive any handler with a fake context and no DML                                                                                                                                                                  |
| **Test data factory**         | `TestDataFactory.createAccounts`, `createOpportunities` and `createUser`, with field overrides and a `doInsert` flag                                                                                                                                                                                        |

### Example handlers

- **`AccountTriggerHandler`**
  - Normalises `Website` on insert and update (trim, lower case, no `http(s)://` or trailing `/`).
  - When `Rating` changes to **Hot**, it creates one follow-up Task. Saving the record again does not create a duplicate.
- **`OpportunityTriggerHandler`**
  - Blocks negative amounts and stops a **Closed Won** opportunity from being reopened.
  - When an opportunity becomes Closed Won, it sets the Account type to _Customer - Direct_ and creates a kick-off Task through one Unit of Work. A bulk close of 200 opportunities stays at a handful of DML statements, and a test asserts this.

## Architecture

```mermaid
flowchart TB
    T1[AccountTrigger] --> H1[AccountTriggerHandler]
    T2[OpportunityTrigger] --> H2[OpportunityTriggerHandler]
    H1 -- extends --> B[TriggerHandler<br/>run · dispatch · bypass · recursion]
    H2 -- extends --> B
    B --> C[TriggerContext<br/>real Trigger or fake for tests]
    B --> S{shouldRun?}
    S --> S1[code bypass<br/>static set]
    S --> S2[Trigger_Setting__mdt<br/>Is_Active__c]
    S --> S3[Trigger_Bypass__c<br/>user / profile]
    H1 --> U[UnitOfWork<br/>ordered DML + savepoint]
    H2 --> U
```

```
trigger  ──►  handler.run()
               ├─ outside a trigger? → TriggerHandlerException
               ├─ bypassed in code / metadata / custom setting? → return
               ├─ loop count > max? → TriggerHandlerException
               └─ switch on operationType → beforeInsert(...) ... afterUndelete(...)
```

## Adding a handler for a new object

```apex
public inherited sharing class CaseTriggerHandler extends TriggerHandler {
  protected override void beforeInsert(List<SObject> newRecords) {
    for (Case c : (List<Case>) newRecords) {
      if (c.Priority == null) {
        c.Priority = 'Medium';
      }
    }
  }
}
```

```apex
trigger CaseTrigger on Case(
  before insert,
  before update,
  before delete,
  after insert,
  after update,
  after delete,
  after undelete
) {
  new CaseTriggerHandler().run();
}
```

Optionally, add a `Trigger_Setting__mdt` record named `CaseTriggerHandler` so admins can switch it off. A handler with no record counts as active.

> **About `setMaxLoopCount`.** One DML statement on more than 200 records runs the trigger once per 200-record chunk in the same transaction. Set the limit with that in mind, or rely on `firstTimeOnly` for idempotent side effects.

## Project structure

```
force-app/main/default
├── classes
│   ├── TriggerHandler.cls             # base class: dispatch, bypass, recursion
│   ├── TriggerContext.cls             # wraps Trigger.* (or a fake for tests)
│   ├── TriggerSettings.cls            # Trigger_Setting__mdt + Trigger_Bypass__c
│   ├── UnitOfWork.cls                 # ordered DML with relationships + savepoint
│   ├── AccountTriggerHandler.cls      # example
│   ├── OpportunityTriggerHandler.cls  # example
│   ├── TestDataFactory.cls, TestUtil.cls
│   └── *Test.cls
├── triggers/AccountTrigger, OpportunityTrigger
├── objects/Trigger_Setting__mdt, Trigger_Bypass__c
└── customMetadata/Trigger_Setting.AccountTriggerHandler, Trigger_Setting.OpportunityTriggerHandler
```

## Setup and deploy

Prerequisites: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`), Node 20+, and a Dev Hub or [Developer Edition org](https://developer.salesforce.com/signup).

```bash
git clone https://github.com/waleed43/sf-apex-trigger-framework.git
cd sf-apex-trigger-framework
npm install

sf org login web --set-default-dev-hub --alias devhub
sf org create scratch --definition-file config/project-scratch-def.json --alias tf --set-default --duration-days 7
# or: sf org login web --alias tf --set-default   (Developer Edition)

sf project deploy start
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 10
```

> If your org already has triggers on Account or Opportunity, deploy into a scratch org, or remove the example handlers and triggers first.

## Local checks (no org needed)

```bash
npm run prettier:verify   # Prettier with the Apex plugin (also a syntax check for every class and trigger)
npm run validate:xml      # all metadata XML well-formed
```

This project has no Lightning Web Components, so there are no Jest tests. All behaviour is covered by Apex tests: `TriggerHandlerTest`, `UnitOfWorkTest`, `AccountTriggerHandlerTest` and `OpportunityTriggerHandlerTest`. They need an org to run. In the demo org, all 30 pass with 99.3% coverage (see below).

A GitHub Actions workflow that runs these checks is included at `ci/github-actions-ci.yml`. To enable it, move the file to `.github/workflows/`.

## Skills demonstrated

- Apex design patterns: the template method (virtual handler), the Unit of Work, and dependency injection of the trigger context for testability
- Trigger best practices: one trigger per object, bulk-safe handlers, `System.TriggerOperation` dispatch and minimal DML
- Admin-friendly controls: custom metadata and a hierarchy custom setting for switching automation on and off without a deploy
- Recursion and idempotency handling in multi-trigger transactions
- Testing: unit tests with no DML via a fake context, a test data factory, bulk tests with limit assertions, and rollback tests
- Tooling: Prettier with the Apex plugin and GitHub Actions

## Tested in a Developer Edition org

Deployed with `sf project deploy start` to a free Salesforce Developer Edition org on 2 Dec 2026. The Apex tests were run there with `sf apex run test --code-coverage`:

| Tests | Result      | Coverage of this project's classes and triggers |
| ----- | ----------- | ----------------------------------------------- |
| 30    | all passing | **99.3%** (301/303 lines)                       |

![Apex test results](docs/screenshots/apex-test-results.png)

## Screenshots

These are from the demo org, with clearly fake "Demo" records.

**OpportunityTriggerHandler:** closing a deal as Won set the Account type to _Customer - Direct_ and created the kick-off Task in one Unit of Work.

![Closed Won opportunity with kick-off task](docs/screenshots/closed-won-opportunity.png)

**AccountTriggerHandler:** the Website is normalised, and changing the Rating to Hot created exactly one follow-up Task.

![Account with normalised website and follow-up task](docs/screenshots/account-handler.png)

## Licence

[MIT](LICENSE)
