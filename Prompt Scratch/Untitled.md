# Adaptive Planning Framework Architecture Document

## Introduction

This document outlines the technical architecture for the **Adaptive Project Planning Framework**, an n8n-native system that uses Data Tables for structured storage and AI-powered chat workflows for project management. The architecture implements a three-tier planning hierarchy (Projects → Milestones → Weekly Task Backlogs) with progressive elaboration and adaptive replanning capabilities.

**Relationship to Frontend Architecture**: This is a backend/service-only project. All user interaction occurs through n8n's native chat interface. No separate frontend architecture document is required.

**Core Architectural Challenge**: Design a data model that enables fast scheduling bot queries while maintaining data integrity across n8n Data Tables' REST API without native JOIN support.

### Change Log

|Date|Version|Description|Author|
|---|---|---|---|
|2025-01-XX|1.0|Initial architecture for MVP|Architect Agent|

---

## Starter Template

**N/A - Greenfield n8n Project**

This is a new n8n workspace project built from scratch. No starter templates apply. The architecture will define:

- Custom n8n workflow organization patterns
- Data Tables schema design
- Sub-workflow reusability patterns
- Chat interface conversation flows

---

## High Level Architecture

### Technical Summary

The Adaptive Planning Framework is built entirely within n8n using three core components: **n8n Data Tables** (PostgreSQL-backed) for persistent storage with a hybrid denormalized schema optimized for scheduling bot queries, **n8n Chat workflows** for Planning and Standup Agent interactions using AI Agent nodes with conversational branching, and **n8n Webhook workflows** for scheduling bot integration via REST API.

The architecture employs strategic denormalization to solve n8n Data Tables' JOIN limitation: the Tasks table duplicates `week_start_date` and `project_id` from parent entities, enabling single-query retrieval of weekly task backlogs across multiple projects. This design trades minor redundancy for significant query performance, critical for the scheduling bot's daily operations.

The system uses immutable calendar-anchored week records, preventing denormalization sync issues while preserving historical accuracy when milestones shift. Sub-workflows encapsulate all data operations, automatically maintaining denormalized fields during record creation and ensuring consistency across the data layer.

---

### High Level Overview

**Architectural Style**: n8n Workflow-Based Service Architecture with Data Tables Persistence

**Repository Structure**: Single n8n workspace (cloud or self-hosted) with organized workflow folders

**Service Architecture**: Three logical agent systems implemented as n8n workflow collections:

1. **Planning Agent** - Project initialization, milestone planning, progressive expansion workflows
2. **Standup Agent** - Daily review, cascade analysis, milestone adjustment workflows
3. **Integration Layer** - Webhook endpoints for scheduling bot queries and updates

**Primary Data Flow**: User → Chat Interface → Agent Workflow → Sub-Workflows → Data Tables → Webhook → Scheduling Bot

**Key Architectural Decision**: **Hybrid data model with strategic denormalization** solves n8n's no-JOIN constraint while enabling fast scheduling bot queries (`GET /tasks?week_start_date=X&status=backlog` returns results in single API call).

---

### High Level System Diagram

```mermaid
graph TD
    User[User] -->|Chat Interface| Planning[Planning Agent Workflows]
    User -->|Chat Interface| Standup[Standup Agent Workflows]
    
    Planning -->|CRUD Operations| SubWorkflows[Shared Sub-Workflows]
    Standup -->|CRUD Operations| SubWorkflows
    
    SubWorkflows -->|REST API| DataTables[(n8n Data Tables<br/>PostgreSQL)]
    
    DataTables -->|Query via Webhook| Webhooks[Webhook Workflows]
    Webhooks -->|JSON Response| SchedulingBot[Scheduling Bot<br/>n8n Workflow]
    
    SchedulingBot -->|Update Task Status| Webhooks
    
    DataTables -.->|Audit Trail| AdjustmentsLog[(Adjustments Log)]
    
    style DataTables fill:#4A90E2
    style Planning fill:#7ED321
    style Standup fill:#F5A623
    style Webhooks fill:#BD10E0
    style SchedulingBot fill:#50E3C2
```

---

### Architectural Patterns

**1. Workflow-Based Service Architecture**

- Each "service" is a collection of n8n workflows organized by responsibility
- Sub-workflows provide reusable logic (analogous to shared libraries)
- _Rationale:_ Native to n8n platform, enables visual workflow debugging and modification

**2. Strategic Denormalization (Hybrid Data Model)**

- Separate tables for entities but duplicate frequently-queried fields
- Tasks table includes `week_start_date` and `project_id` copied from parent entities
- _Rationale:_ Eliminates multi-query JOINs for scheduling bot's primary use case while maintaining update simplicity

**3. Immutable Calendar Anchors**

- Week records use immutable `week_start_date` as calendar identifiers
- Timeline shifts create new week records rather than modifying existing ones
- _Rationale:_ Prevents denormalization sync complexity and preserves historical accuracy

**4. Sub-Workflow Encapsulation**

- All Data Tables operations wrapped in reusable sub-workflows
- Sub-workflows enforce denormalization consistency automatically
- _Rationale:_ Single source of truth for data operations, reduces workflow duplication

**5. Conversational State Management**

- Workflow execution data stores conversation context within agent sessions
- Data Tables used for persistent state (selected project_id, expansion horizon)
- _Rationale:_ Leverages n8n's built-in execution context while persisting critical state

**6. Append-Only Audit Trail**

- Adjustments Log never updates, only appends
- Captures all planning changes with reasoning
- _Rationale:_ Provides complete history for cascade analysis and decision review

---

## Data Model - Hybrid Schema Design

### Schema Overview

The data model uses **strategic denormalization** to optimize for n8n Data Tables' REST API access pattern while maintaining data integrity through sub-workflow encapsulation.

**Core Principle**: Duplicate frequently-queried foreign keys into child tables to enable single-query retrieval without JOINs.

---

### Database Schema

#### Projects Table

```sql
Projects (
  id UUID PRIMARY KEY,
  title TEXT NOT NULL,
  description TEXT,
  start_date DATE,
  end_date DATE,
  status TEXT NOT NULL, -- active/completed/on_hold
  milestone_granularity TEXT, -- monthly/quarterly/both
  expansion_horizon INTEGER DEFAULT 2, -- weeks ahead to expand
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
)
```

**Purpose**: Top-level project container with configuration settings

**Key Fields**:

- `expansion_horizon`: Controls how many weeks ahead Planning Agent expands
- `milestone_granularity`: Determines milestone structure strategy

---

#### Milestones Table

```sql
Milestones (
  id UUID PRIMARY KEY,
  project_id UUID NOT NULL, -- foreign key to Projects
  project_title TEXT, -- DENORMALIZED for display convenience
  title TEXT NOT NULL,
  success_criteria TEXT,
  target_date DATE,
  status TEXT NOT NULL, -- planned/in_progress/completed/adjusted
  granularity TEXT, -- monthly/quarterly
  created_at TIMESTAMP DEFAULT NOW()
)
```

**Denormalization Note**: `project_title` copied for convenience in milestone displays without project lookup

---

#### Weeks Table

```sql
Weeks (
  id UUID PRIMARY KEY,
  milestone_id UUID NOT NULL, -- foreign key to Milestones
  project_id UUID NOT NULL, -- DENORMALIZED - enables project filtering
  week_start_date DATE NOT NULL, -- IMMUTABLE - calendar anchor
  theme TEXT,
  deliverables TEXT,
  status TEXT NOT NULL, -- planned/active/completed
  created_at TIMESTAMP DEFAULT NOW()
)
```

**CRITICAL Denormalization**: `project_id` enables filtering weeks by project without joining through Milestones

**Design Decision**: `week_start_date` is IMMUTABLE - represents fixed calendar week, not timeline placeholder

---

#### Tasks Table (Highly Denormalized)

```sql
Tasks (
  id UUID PRIMARY KEY,
  week_id UUID NOT NULL, -- foreign key to Weeks
  project_id UUID NOT NULL, -- DENORMALIZED - enables direct project filtering
  week_start_date DATE NOT NULL, -- DENORMALIZED - KEY for scheduling bot queries
  title TEXT NOT NULL,
  description TEXT,
  time_estimate_minutes INTEGER NOT NULL,
  status TEXT NOT NULL, -- backlog/scheduled/in_progress/completed/blocked/deferred/cancelled
  dependencies JSON, -- array of task UUIDs: ["uuid1", "uuid2"]
  tags JSON, -- array of strings: ["critical-path", "frontend"]
  notes TEXT, -- for blocker descriptions, etc.
  created_by TEXT, -- planning_agent/standup_agent/human
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
)
```

**CRITICAL Denormalization Strategy**:

- `project_id`: Copied from parent Week → enables `WHERE project_id = X` without joins
- `week_start_date`: Copied from parent Week → enables `WHERE week_start_date = 'YYYY-MM-DD'` without joins

**Scheduling Bot Query Optimization**:

```sql
-- Single query, no joins required
SELECT * FROM Tasks 
WHERE week_start_date = '2025-10-06' 
  AND status = 'backlog'
  AND project_id = 'uuid'; -- optional
```

**JSON Fields**:

- `dependencies`: Array of UUIDs for prerequisite tasks
- `tags`: Array of strings for categorization and filtering

---

#### Adjustments Log Table (Append-Only)

```sql
AdjustmentsLog (
  id UUID PRIMARY KEY,
  entity_type TEXT NOT NULL, -- task/week/milestone/project
  entity_id UUID NOT NULL,
  change_type TEXT NOT NULL, -- status_change/time_adjustment/milestone_adjustment/etc
  reason TEXT,
  timestamp TIMESTAMP DEFAULT NOW(),
  actor TEXT NOT NULL, -- human/planning_agent/standup_agent/scheduling_bot
  propagated_to JSON -- array of affected entity UUIDs
)
```

**Design**: Append-only audit trail, never updates or deletes

**Purpose**: Complete history for cascade analysis and decision review

---

### Data Model Diagram

```mermaid
erDiagram
    PROJECTS ||--o{ MILESTONES : contains
    MILESTONES ||--o{ WEEKS : contains
    WEEKS ||--o{ TASKS : contains
    
    PROJECTS {
        uuid id PK
        text title
        text description
        date start_date
        date end_date
        text status
        text milestone_granularity
        int expansion_horizon
        timestamp created_at
    }
    
    MILESTONES {
        uuid id PK
        uuid project_id FK
        text project_title "DENORM"
        text title
        text success_criteria
        date target_date
        text status
        text granularity
    }
    
    WEEKS {
        uuid id PK
        uuid milestone_id FK
        uuid project_id "DENORM"
        date week_start_date "IMMUTABLE"
        text theme
        text deliverables
        text status
    }
    
    TASKS {
        uuid id PK
        uuid week_id FK
        uuid project_id "DENORM"
        date week_start_date "DENORM"
        text title
        text description
        int time_estimate_minutes
        text status
        json dependencies
        json tags
        text notes
        text created_by
    }
    
    ADJUSTMENTSLOG {
        uuid id PK
        text entity_type
        uuid entity_id
        text change_type
        text reason
        timestamp timestamp
        text actor
        json propagated_to
    }
```

---

## n8n Workflow Architecture

### Workflow Organization Structure

```
n8n Workspace/
├── 📁 Data-Layer/
│   ├── Sub_Projects_Create
│   ├── Sub_Projects_Get
│   ├── Sub_Projects_Update
│   ├── Sub_Projects_List
│   ├── Sub_Milestones_Create
│   ├── Sub_Milestones_GetByProject
│   ├── Sub_Milestones_Update
│   ├── Sub_Weeks_Create
│   ├── Sub_Weeks_GetByMilestone
│   ├── Sub_Weeks_Update
│   ├── Sub_Tasks_Create
│   ├── Sub_Tasks_GetByWeek
│   ├── Sub_Tasks_Update
│   ├── Sub_Tasks_BulkUpdate
│   └── Sub_AdjustmentsLog_Create
│
├── 📁 Planning-Agent/
│   ├── Chat_PlanningAgent_InitializeProject
│   ├── Chat_PlanningAgent_MilestoneGranularity
│   ├── Chat_PlanningAgent_HighLevelMilestones
│   ├── Chat_PlanningAgent_ExpandNextWeeks
│   └── Chat_PlanningAgent_ProjectSelection
│
├── 📁 Standup-Agent/
│   ├── Chat_StandupAgent_DailyReview
│   ├── Chat_StandupAgent_RoadblockAssessment
│   ├── Chat_StandupAgent_NearFutureReview
│   ├── Chat_StandupAgent_CascadeAnalysis
│   └── Chat_StandupAgent_MilestoneAdjustment
│
└── 📁 Integration-Webhooks/
    ├── Webhook_GetWeeklyBacklog
    ├── Webhook_UpdateTaskStatus
    ├── Webhook_MultiProjectTaskPool
    └── Webhook_GetAdjustmentHistory
```

---

## Sub-Workflow Patterns (Data Layer)

### Example: Create Task Sub-Workflow

**Purpose**: Encapsulates task creation with automatic denormalization

```mermaid
graph LR
    Start([Sub-Workflow Input]) --> ValidateWeekID[Validate week_id exists]
    ValidateWeekID --> GetWeekData[Get Week Record<br/>Data Tables Node]
    GetWeekData --> ExtractFields[Extract:<br/>- project_id<br/>- week_start_date]
    ExtractFields --> CreateTask[Create Task Record<br/>Data Tables Node<br/>Copy denormalized fields]
    CreateTask --> LogCreation[Log to Adjustments<br/>Optional]
    LogCreation --> Return([Return task_id])
    
    style GetWeekData fill:#4A90E2
    style CreateTask fill:#4A90E2
    style ExtractFields fill:#F5A623
```

**Key Nodes**:

1. **Manual Trigger / Execute Workflow Trigger** - Accepts input parameters
2. **Data Tables (Read)** - Fetch parent Week record
3. **Code Node** - Extract project_id and week_start_date from Week
4. **Data Tables (Create)** - Insert Task with denormalized fields
5. **Execute Workflow (optional)** - Call Sub_AdjustmentsLog_Create
6. **Respond to Workflow** - Return created task_id

**Denormalization Enforcement**: This sub-workflow automatically copies `project_id` and `week_start_date` from the parent Week, ensuring consistency.

---

### Example: Get Tasks By Week Sub-Workflow

```mermaid
graph LR
    Start([Input: week_id, status]) --> BuildQuery[Build Query<br/>Code Node]
    BuildQuery --> QueryTasks[Query Tasks Table<br/>Data Tables Node<br/>Filter by week_id + status]
    QueryTasks --> FormatResponse[Format JSON Response<br/>Code Node]
    FormatResponse --> Return([Return task array])
    
    style QueryTasks fill:#4A90E2
    style BuildQuery fill:#F5A623
```

**Key Nodes**:

1. **Manual Trigger / Execute Workflow Trigger** - Accepts week_id, status (optional)
2. **Code Node** - Build Data Tables query filter
3. **Data Tables (Read Many)** - Execute query
4. **Code Node** - Format results as JSON array
5. **Respond to Workflow** - Return task array

---

## Planning Agent Workflow Patterns

### Example: Project Initialization Chat Workflow

**User Flow**: User starts chat → AI validates idea → AI validates timeframe → Project created

```mermaid
graph TD
    Start([Chat Trigger]) --> Welcome[Welcome Message<br/>AI Agent Node]
    Welcome --> AskIdea[Ask for Project Idea<br/>AI Agent Node]
    AskIdea --> CaptureIdea[Capture Response<br/>Wait Node]
    CaptureIdea --> ValidateIdea[Assess Feasibility<br/>AI Agent Node + Code]
    ValidateIdea --> IdeaConfirm{User Confirms?}
    
    IdeaConfirm -->|No| AskIdea
    IdeaConfirm -->|Yes| AskTimeframe[Ask for Timeframe<br/>AI Agent Node]
    
    AskTimeframe --> CaptureTime[Capture Response<br/>Wait Node]
    CaptureTime --> ValidateTime[Assess Timeline<br/>AI Agent Node + Code]
    ValidateTime --> TimeConfirm{User Confirms?}
    
    TimeConfirm -->|No| AskTimeframe
    TimeConfirm -->|Yes| CreateProject[Execute Sub_Projects_Create<br/>Execute Workflow Node]
    
    CreateProject --> Confirm[Confirmation Message<br/>Send to AI Agent]
    Confirm --> NextSteps[Offer Milestone Planning<br/>AI Agent Node]
    NextSteps --> End([End])
    
    style Welcome fill:#7ED321
    style AskIdea fill:#7ED321
    style ValidateIdea fill:#F5A623
    style CreateProject fill:#4A90E2
```

**Key Nodes**:

1. **Chat Trigger** - Activates on user message
2. **AI Agent Node** - Conversational prompts and validation
3. **Wait Node** - Captures user responses
4. **Code Node** - Extracts and validates user input
5. **Execute Workflow** - Calls Sub_Projects_Create
6. **AI Agent Response** - Confirms and guides next steps

**State Management**: Store validated project data in workflow execution context until creation confirmed.

---

### Example: Progressive Expansion Workflow

```mermaid
graph TD
    Start([Chat Trigger]) --> SelectProject[Project Selection<br/>If multiple projects<br/>AI Agent + Code]
    SelectProject --> GetProject[Get Project Config<br/>Sub_Projects_Get]
    GetProject --> GetNextMilestone[Find Next Unexpanded<br/>Sub_Milestones_GetByProject<br/>+ Code Filter]
    
    GetNextMilestone --> GenerateWeeks[AI Generates Weekly Breakdown<br/>AI Agent Node<br/>Creates themes + deliverables]
    GenerateWeeks --> LoopWeeks{For each week<br/>in horizon}
    
    LoopWeeks --> CreateWeek[Create Week Record<br/>Sub_Weeks_Create]
    CreateWeek --> GenerateTasks[AI Generates Tasks<br/>AI Agent Node<br/>For this week]
    GenerateTasks --> LoopTasks{For each task}
    
    LoopTasks --> CreateTask[Create Task Record<br/>Sub_Tasks_Create<br/>Auto-denormalizes]
    CreateTask --> LoopTasks
    
    LoopTasks -->|Done| LoopWeeks
    LoopWeeks -->|Done| Summary[Summary Message<br/>AI Agent Response<br/>X weeks, Y tasks created]
    Summary --> End([End])
    
    style GenerateWeeks fill:#7ED321
    style GenerateTasks fill:#7ED321
    style CreateWeek fill:#4A90E2
    style CreateTask fill:#4A90E2
```

**Key Nodes**:

1. **Chat Trigger** - User requests expansion
2. **AI Agent Node** - Project selection if needed
3. **Execute Workflow** - Multiple sub-workflow calls
4. **AI Agent Node** - Generates weekly themes and task details
5. **Loop Node** - Iterate weeks and tasks
6. **Code Node** - Parse AI output and format for Data Tables

**AI Agent Prompt Pattern**:

```
"Generate 2 weekly mini-milestones for milestone: [title].
Each week should have:
- Theme (one sentence)
- 3-5 key deliverables
Format as JSON array."
```

---

## Standup Agent Workflow Patterns

### Example: Daily Review Workflow

```mermaid
graph TD
    Start([Chat Trigger]) --> SelectProject[Project Selection<br/>AI Agent]
    SelectProject --> GetCurrentWeek[Calculate Current Week<br/>Code Node<br/>week_start_date = Monday]
    GetCurrentWeek --> GetTasks[Get Week's Tasks<br/>Sub_Tasks_GetByWeek]
    
    GetTasks --> DisplayTasks[Display Tasks<br/>AI Agent Node<br/>Show status]
    DisplayTasks --> AskCompletion[Ask: Mark Completed?<br/>AI Agent + Wait]
    AskCompletion --> ParseResponse[Parse User Response<br/>Code Node]
    
    ParseResponse --> LoopCompleted{For each<br/>completed}
    LoopCompleted --> UpdateComplete[Update Status<br/>Sub_Tasks_Update<br/>status='completed']
    UpdateComplete --> LoopCompleted
    
    LoopCompleted -->|Done| AskBlocked[Ask: Any Blocked?<br/>AI Agent + Wait]
    AskBlocked --> HandleBlocked{Has blocked?}
    
    HandleBlocked -->|Yes| CaptureBlocker[Capture Blocker Reason<br/>AI Agent + Code]
    CaptureBlocker --> UpdateBlocked[Update Task<br/>Sub_Tasks_Update<br/>status='blocked'<br/>notes=blocker]
    UpdateBlocked --> LogBlocked[Log Adjustment<br/>Sub_AdjustmentsLog_Create]
    
    HandleBlocked -->|No| Summary[Summarize Session<br/>AI Agent Response]
    LogBlocked --> Summary
    Summary --> End([End])
    
    style DisplayTasks fill:#F5A623
    style AskCompletion fill:#F5A623
    style UpdateComplete fill:#4A90E2
    style UpdateBlocked fill:#4A90E2
```

**Key Pattern**: Chat → Query → Display → Capture Input → Update → Log

---

### Example: Cascade Analysis Workflow

```mermaid
graph TD
    Start([After Near-Future Review]) --> GetNextTwoWeeks[Get Next 2 Weeks<br/>Sub_Weeks_GetByMilestone<br/>+ Date Filter]
    GetNextTwoWeeks --> LoopWeeks{For each week}
    
    LoopWeeks --> GetWeekTasks[Get Week Tasks<br/>Sub_Tasks_GetByWeek<br/>status='backlog']
    GetWeekTasks --> SumTime[Calculate Total Time<br/>Code Node<br/>Sum time_estimate_minutes]
    
    SumTime --> CheckCapacity{> 2400 min<br/>40 hours?}
    CheckCapacity -->|Yes| FlagOverload[Flag Overload<br/>AI Agent Warning]
    CheckCapacity -->|No| LoopWeeks
    
    FlagOverload --> AskAdjust[Ask: Adjust Milestone?<br/>AI Agent + Wait]
    AskAdjust --> UserDecision{User chooses?}
    
    UserDecision -->|No Adjustment| LogDecision[Log Decision<br/>Sub_AdjustmentsLog_Create<br/>reason='user declined']
    UserDecision -->|Adjust Milestone| CaptureChanges[Capture New Details<br/>AI Agent + Wait]
    
    CaptureChanges --> UpdateMilestone[Update Milestone<br/>Sub_Milestones_Update<br/>status='adjusted']
    UpdateMilestone --> LogAdjustment[Log Adjustment<br/>Sub_AdjustmentsLog_Create<br/>propagated_to=[weeks,tasks]]
    
    LogDecision --> LoopWeeks
    LogAdjustment --> LoopWeeks
    LoopWeeks -->|Done| Summary[Summary Message<br/>AI Agent Response]
    Summary --> End([End])
    
    style SumTime fill:#F5A623
    style FlagOverload fill:#F5A623
    style UpdateMilestone fill:#4A90E2
    style LogAdjustment fill:#4A90E2
```

**Key Logic**: Calculate → Detect → Flag → Confirm → Update → Log

---

## Integration Webhook Patterns

### Example: Get Weekly Backlog Webhook

**Scheduling Bot Query**: `GET /webhook/get-weekly-backlog?week_start_date=2025-10-06&status=backlog&project_id=uuid`

```mermaid
graph LR
    Start([Webhook Trigger<br/>GET Request]) --> ExtractParams[Extract Query Params<br/>Code Node]
    ExtractParams --> ValidateDate[Validate Date Format<br/>Code Node]
    ValidateDate --> Valid{Valid?}
    
    Valid -->|No| Return400[Return 400 Error<br/>Respond to Webhook]
    Valid -->|Yes| BuildQuery[Build Query Filter<br/>Code Node]
    
    BuildQuery --> QueryTasks[Query Tasks Table<br/>Data Tables Node<br/>WHERE week_start_date=X<br/>AND status=Y<br/>AND project_id=Z optional]
    
    QueryTasks --> FormatJSON[Format Response<br/>Code Node<br/>Array of tasks]
    FormatJSON --> Return200[Return 200 + JSON<br/>Respond to Webhook]
    
    style ValidateDate fill:#F5A623
    style QueryTasks fill:#4A90E2
    style FormatJSON fill:#F5A623
```

**Response Format**:

```json
{
  "tasks": [
    {
      "task_id": "uuid",
      "title": "Implement auth API",
      "description": "Build JWT endpoints",
      "time_estimate_minutes": 180,
      "dependencies": ["uuid1"],
      "tags": ["backend", "critical-path"],
      "project_id": "uuid",
      "week_start_date": "2025-10-06"
    }
  ]
}
```

**Key Advantage**: Single query to Tasks table, no joins required due to denormalization.

---

## (To Be Continued...)

_Next sections to add:_

- Tech Stack Details
- Error Handling Strategy
- Testing Strategy
- Deployment & Operations
- Security Considerations