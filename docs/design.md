#  Test Executor Service Design

## Overview

This apps launches on the Kubernetes cluster for the Control System Host.  It's job is to run scripts that are designed by test personnel.  Additionally, it can run more complex operations which don't fit well into the role of the Control System Service.

The Control System Service will issue commands to this service by launching an interactive session with the script in question.  The executor will be responsible for all stages until the session is completed.

### Objectives

- Sessions are launched by the Control System Service or other Test Executor sessions.
- Services can be aborted mid run at any time.
- Sessions can be launched in parallel.
- Sessions can wait for stimulus from external sources.
    - Ex:  UI commands sent from the C2 UI.
    - Ex: Waiting on another session to complete.


## Delete Me: Ideas

- Scripts are in Python
- The Executor packages a Python interpreter which has the number of modules pared down.
- The Executor provides an API for doing the major actions:
    - Issuing commands to the Control System Service
    - Wait for external stimulus
    - What else?

### Launch model — a session IS a container

- "Launching a session" is just a Kubernetes API call: the CSS starts an executor container with the script + parameters passed as container arguments. No TES daemon, no session-management protocol.
- The executor is a container image packaging a pared-down Python runtime + an entrypoint; args = which script to run + its parameters (e.g. payload ID).
- Session lifecycle == container lifecycle, so the hard parts come free:
    - Completion = container exit status / exit code
    - Abort mid-run = pod kill
    - Parallel sessions = N containers
    - Logging = stdout/stderr → cluster logging → C2 UI step tracking
    - Status = pod status; script progress reporting rides the same channel

### Session ownership — AD1.1 Phase 2 as the worked example

- The CSS launches a TES session (TES itself is on-demand, launched per session). The session owns the whole orchestration span — e.g. AD1.1 Phase 2, US-3.04 through US-3.21:
    - Launch the Ingest Service (via CSS command)
    - Issue the staging-search command to IS
    - Return the payload list toward the UI
    - Wait for stimulus — the user's Select + Ingest click is the external stimulus
    - Issue the ingest command to IS with the selected payload
    - Tear down the Ingest Service (via CSS command)
    - Session completes → status flows back to CSS → UI
- This keeps sequencing entirely out of the CSS: the CSS launches the session and relays status, but never runs follow-on actions itself.

### Boundary — scripts configure, services execute

- Scripts' job is limited to how other apps get configured and commanded: start/stop/configure a service, issue its documented commands, pass it parameters, wait on results.
- Scripts must NOT reimplement a service's own function — e.g. the ingest pipeline (unpack → manifest → validate → uploads) belongs inside the Ingest Engine. The script sends `ingest payload X`; the engine owns every internal step and reports progress/status back.
- Consequence for the script API: commands should be coarse, service-level operations (a service's public command surface), not step-by-step remote control of its internals.

### Command path — direct vs. CSS-forwarded

- The internal command contract already has subsystem start/stop/configure messages; a session script can either:
    - publish a command to a service's subject directly (script → IS), or
    - forward the command through the CSS (script → CSS → IS).
- CSS-forwarding is likely the better default: every script action lands in one centralized command/status stream, which gives thorough logging and lets the C2 UI render step-by-step progress for free. The CSS stays a dumb relay + observability point — still no sequencing logic.
- Direct subjects could remain an opt-in for cases where the CSS hop adds nothing (high-frequency polling, bulk data).

### Additional executor API candidates (the "What else?")

- Report progress / step status back to the CSS → UI tracking interface
- Receive session parameters (e.g. the selected payload ID injected by CSS at launch)
- Abort / cancel handling for mid-run sessions
- Result/completion status returned at session end



----

## Optional Courses of Action

### Course 1: Limited script run by the TES

- 1: The operator opens the ingest tab on the GUI
- 2: The operator selects "Start Ingest" button
    - 2.1: The GUI sends a "workflow" command to the CSS to start the ingest service
        - 2.1.1: This is not a subsystem/app, but rather a "script"
        - 2.1.2: The CSS receives this command and locates the script
        - 2.1.3: The CSS issues a command to the "Orchestrator" to launch a session of the Executor Service with the script to run
        - **Note:** The orchestrator is undefined at this point.  Perhaps just the Kubernetes API? Argo Workflows? TBD
    - 2.2: The GUI transitions to a page to select the payload to ingest.
        - 2.2.1: The GUI waits for a response by the CSS

- 3: The Executor Service starts
    - 3.1: The ES pulls the script from the lab's designated scripts Git repository (ingested/versioned like other test artifacts)
    - 3.2: The ES executes the script

- 4: The Ingest Script which is run by the ES does the following:
    - 4.1: The ES launches the Ingest Service
    - 4.2: The Ingest Service sets it's status to "Standby"
    - 4.3: The ES issues checks to the CSS to verify when the Ingest Service session is ready.
    - 4.4: The ES issues a command to the Ingest Service to query available payloads
    - 4.5: The ES receives the list of payloads from the Ingest Service
    - 4.6: The ES forwards the list to the CSS
    - 4.7: The CSS forwards the list to the GUI

- 5: The GUI receives the list of the available payloads
    - 5.1: The user selects a payload to ingest
    - 5.2: The GUI sends a command to the CSS to ingest the selected payload
    - 5.3: The CSS forwards the command to the Executor Service

- 6: The Executor Service receives the command
    - 6.1: The Executor Service issues a command to the Ingest Service to ingest the selected payload
    - 6.2: The Executor Service queries the Ingest Service to verify it's transitioned to Processing
    - 6.3: The Ingest Service sets it's internal status to "Processing"
    - 6.4: The Ingest Service stages the payload
    - 6.5: The Ingest service does the remaining steps
    - 6.6: The Ingest Service sets it's internal status to "Complete"
    - 6.7: The Executor Service waits for the Ingest Service to complete
    - 6.8: The Executor Service sends a command to the CSS to notify it of the completion
    - 6.9: The CSS forwards the command to the GUI
    - 6.10: The Executor Service sends a command to tear down the Ingest Service
    - 6.11: The Executor Service sends a signal to itself to tear itself down

#### Course 1 — Notes

- **The ES is the required middleman**: the CSS knows about the ES session because it launched it, but has no clean way of knowing about the IS session. All service coordination inside a session routes through the ES.
- **Script source**: scripts live in the lab's designated Git repository — a set repo they get ingested to, versioned alongside other test artifacts.

#### Messaging API Ideas

Direction decided: **one internal protocol — protobuf messages over a brokered message bus**. External C2 APIs stay REST; internally there is a single transport. NATS is the leading broker candidate (subjects, request/reply, JetStream persistence, trivial K8s footprint); ZeroMQ is the fallback (brokerless — no persistence/replay, late subscribers miss events, manual endpoint management).

Both planes ride subjects:

- **Command plane** (request/reply): GUI→CSS→ES stimulus, ES→IS commands, aborts. NATS request/reply or a thin RPC shim gives us ack semantics; error details ride in the response proto, not transport status codes.
- **Event plane** (broadcast): service state transitions, session progress. Multiple consumers (CSS, C2 UI, logger) subscribe to the same subjects for free.

What we give up vs. a generated-RPC transport: operation-level stubs, deadline/cancellation propagation, and flow control — all reimplemented once in a shared shim rather than per-service. What we gain: one mental model, pub/sub for free, no inbound listeners on on-demand pods (everything dials out to the broker), and persistence/replay for late joiners.

Type-safety convention: **one message type per subject, two at most** (e.g. a command + its reply on a request/reply pair). This keeps deserialization unambiguous — no `Any` envelope needed — and keeps wildcard subscriptions type-safe. Enforceable as a subject↔type map next to the `.proto` files (in `tmns_silo_types`), checkable in CI rather than a hard broker limit.

Types-package direction: `tmns_silo_types` is the home of the **messages only** — `.proto` sources + generated `tmns_silo_types` bindings for every internal command/event; no service definitions are generated. The Python package can later grow a thin networking wrapper around it: subject↔type map, publish/subscribe helpers, request/reply shim, and `wait_for(service, state)`-style primitives — keeping the wire knowledge in one library every service imports.

#### TODO / Open Items

- [ ] **OI-1** — **Messaging / stimulus protocol**: direction set — protos over a brokered bus (NATS candidate). Remaining work: subject taxonomy, request/reply + correlation shim design, broker selection confirmation, and how protos map to subjects in `tmns_silo_types`.
- [ ] **OI-2** — **Event-driven status waits**: 4.3 and 6.7 are candidates to become event-driven — services publish state transitions and the script subscribes rather than polls. Either way, the script API needs optimized wait primitives (e.g. `wait_for(service, state)`).
- [ ] **OI-3** — **Error branching**: hash out the failure paths — IS errors mid-Processing, user aborts mid-run, the ES session itself gets killed. Teardown must run on every exit path (try/finally semantics); decide how partial-ingest cleanup works.
- [ ] **OI-4** — **Manifest confirmation gate**: add steps so that after the IS unpacks and reads the manifest, a summary is shown to the user and the flow waits for confirmation before continuing. Implies the IS ingest is two-phase (prepare → confirm) or the script issues separate prepare/execute commands — decide which.

