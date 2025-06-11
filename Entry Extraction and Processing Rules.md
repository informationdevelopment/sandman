**Business Rules**

### 1. Intrinsic State & Type Classification (`Get-ScenariosFromReport.ps1`)

This is the first layer of classification, happening right at data extraction. We map the raw state from the report to a standardized `ScenarioType` integer. This is a purely intrinsic attribute.

**Business Rules:**

| Raw State from Report      | `ScenarioType` | Intrinsic Meaning                                  |
| -------------------------- | :-------------: | -------------------------------------------------- |
| "Active"                   |        0        | The system is on and in use.                       |
| "Screen Off"               |        1        | Display is off, but the system is not asleep.      |
| "Sleep"                    |        2        | Low-power sleep state (S3).                        |
| "Hibernate"                |        5        | Zero-power hibernate state (S4).                   |
| "Shutdown (Hybrid)"        |        6        | Fast Startup shutdown state.                       |
| "Shutdown"                 |        6        | A full shutdown.                                   |
| "Abnormal Shutdown"        |        7        | Unexpected power loss or crash.                    |
| "Bugcheck"                 |        7        | A Blue Screen of Death (BSOD) has occurred.        |
| *Anything else*            |        0        | Default to "Active" if state is unknown.           |

### 2. Event Categorization (`Get-EventTimeline.ps1`)

This layer adds more granular, intrinsic categories to each individual event as it's placed on the timeline.

**Business Rules:**

| `EventCategory`            | Triggering `EventName`(s) from Report                                  |
| -------------------------- | ---------------------------------------------------------------------- |
| **Human Input**            | "Lid", "Power Button", "Input Mouse", "Input Touchpad"                 |
| **Power Change**           | "Power Source Changed", "SwitchToAC", "SwitchToDC"                     |
| **Battery Management**     | "Hibernate from Sleep.*Battery", "Reserve Battery", "Standby Battery", "Restricted Standby", "Battery Drain" |
| **Power State Change**     | "Hibernate, or Shutdown", "Transition To Sleep"                        |
| **System Operations**      | "Application API", "Kernel API", "Boot", "Initialization"              |
| **Display Management**     | "Video Idle Timeout", "MonitorOff", "MonitorOn"                        |
| **Maintenance**            | "Maintenance Scheduler", "Windows Update"                              |
| **Period Transition**      | "Start of Period", "End of Period" (Our synthetic events)              |
| **Other**                  | Any event not matching the above categories.                           |

### 3. Availability State (Online vs. Offline) (`Trace-EventChain.ps1`)

This is a **contextual determination** made at the very beginning of the analysis. The system checks what state the computer was in *at the target time*. This is the most crucial classification for the final verdict.

**Business Rules:**

| State at Target Time       | Logic                                                            | Is Available? |
| -------------------------- | ---------------------------------------------------------------- | :-----------: |
| **Sleep**                  | `ScenarioType` is `2`                                            |       ❌       |
| **Hibernate**              | `ScenarioType` is `5`                                            |       ❌       |
| **Screen Off**             | `ScenarioType` is `1`                                            |       ❌       |
| **Hybrid Shutdown**        | `ScenarioType` is `6` AND `EnterReason` is "Application API" AND `Duration` > 1 hour |       ❌       |
| **Active** or others       | Any other state not explicitly defined as unavailable.           |       ✅       |

### 4. Root Cause Type (Human vs. System) (`Trace-EventChain.ps1`)

This is the final and most complex classification. After determining the system is **unavailable**, the algorithm traces backward from the unavailable state's beginning, applying a hierarchical set of rules to find the true root cause. It's highly contextual.

**Business Rules (in order of priority):**

1.  **Direct Human Action (Always the Root Cause - Halts Search)**
    *   **Rule**: If a "Lid" or "Power Button" event is found, it is the root cause.
    *   **Rule**: If an AC power disconnect is found (`EventType` "Exit" and `PowerSource` "AC Power"), it is the root cause.
    *   **Logic**: These are direct, unambiguous user actions that override any subsequent system behavior. The search stops immediately.

2.  **System Consequence (Intermediate - Does Not Halt Search)**
    *   **Rule**: If a battery management event ("Reserve Battery", "Restricted Standby", etc.) or a display timeout ("MonitorOff") is found, it is noted as a *candidate* cause, but the search **continues backward**.
    *   **Logic**: These events are almost always *consequences* of a prior decision (like leaving a laptop unplugged). The algorithm needs to keep looking for that original decision.

3.  **Application API as Hybrid Shutdown Trigger (Contextual Root Cause)**
    *   **Rule**: If the backward trace encounters an "Application API" event that we know initiated the current "Hybrid Shutdown" state, this is the root cause.
    *   **Logic**: This correctly identifies that a system process, not a direct user action, started the long unavailable period.

4.  **System Operation (Lowest Priority Candidate)**
    *   **Rule**: If other system events like "Kernel API" or "Boot" are found, they are considered the lowest-priority candidate for the root cause.
    *   **Logic**: These are only chosen if no other more specific cause (human or system consequence) is found in the causal chain.

**Causal Break Logic**: The entire root cause analysis is bounded by the last known "Available" period. If the system was active for 3 hours, the algorithm will not trace back to events that occurred before that active period began, preventing incorrect attribution of distant, unrelated events.

This multi-layered approach—from intrinsic event types to contextual availability and finally to hierarchical, time-aware causal analysis—is what gives the Sandman system its power and accuracy.