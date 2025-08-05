# Blockchain-Based Public Legal Aid and Court Services

A comprehensive blockchain system for managing public legal aid services, court operations, and judicial processes using Clarity smart contracts on the Stacks blockchain.

## System Overview

This system consists of five interconnected smart contracts that handle different aspects of public legal services:

### 1. Legal Aid Eligibility Verification Contract (`legal-aid-eligibility.clar`)
- Determines qualification for free legal representation
- Verifies income thresholds and asset limits
- Tracks eligibility status and renewal dates
- Maintains privacy while ensuring transparency

### 2. Court Scheduling and Case Management Contract (`court-scheduling.clar`)
- Coordinates court hearings and schedules
- Tracks case progress and status updates
- Manages courtroom assignments and availability
- Handles scheduling conflicts and rescheduling

### 3. Public Defender Assignment Contract (`public-defender-assignment.clar`)
- Matches defendants with available public defense attorneys
- Tracks attorney workloads and availability
- Manages case assignments and transfers
- Ensures fair distribution of cases

### 4. Fine and Restitution Payment Contract (`fine-payment.clar`)
- Processes court-ordered payments and fines
- Tracks payment compliance and schedules
- Manages payment plans and installments
- Handles late fees and penalties

### 5. Jury Duty Management Contract (`jury-duty.clar`)
- Selects and notifies citizens for jury service
- Manages jury pools and random selection
- Tracks service history and exemptions
- Handles scheduling and notifications

## Key Features

- **Transparency**: All processes are recorded on the blockchain for public accountability
- **Privacy Protection**: Sensitive personal information is hashed or encrypted
- **Automated Workflows**: Smart contracts automate routine administrative tasks
- **Fair Distribution**: Algorithmic assignment ensures equitable resource allocation
- **Compliance Tracking**: Real-time monitoring of legal obligations and deadlines

## Technical Architecture

### Data Types
- **Principal**: User addresses and contract identifiers
- **Uint**: Numeric values for IDs, amounts, and timestamps
- **String-ascii**: Text data for names, descriptions, and statuses
- **Bool**: Boolean flags for eligibility, availability, and compliance
- **Optional**: Nullable values for flexible data handling

### Error Handling
Each contract implements comprehensive error codes for:
- Authorization failures
- Invalid input parameters
- Resource not found errors
- Business logic violations
- System state conflicts

### Security Features
- Role-based access control
- Input validation and sanitization
- State consistency checks
- Overflow protection
- Reentrancy guards

## Installation and Setup

1. Install Clarinet CLI
2. Clone this repository
3. Run `clarinet check` to validate contracts
4. Run `npm test` to execute the test suite
5. Deploy contracts using `clarinet deploy`

## Testing

The system includes comprehensive tests using Vitest:
- Unit tests for individual contract functions
- Integration tests for cross-contract workflows
- Edge case and error condition testing
- Performance and gas optimization tests

## Usage Examples

### Check Legal Aid Eligibility
\`\`\`clarity
(contract-call? .legal-aid-eligibility check-eligibility u50000 u10000)
\`\`\`

### Schedule Court Hearing
\`\`\`clarity
(contract-call? .court-scheduling schedule-hearing u1 u1640995200 "Criminal Court")
\`\`\`

### Assign Public Defender
\`\`\`clarity
(contract-call? .public-defender-assignment assign-defender u1 'SP1ATTORNEY...)
\`\`\`

### Process Fine Payment
\`\`\`clarity
(contract-call? .fine-payment make-payment u1 u500)
\`\`\`

### Select Jury Pool
\`\`\`clarity
(contract-call? .jury-duty select-jury-pool u12 u1640995200)
\`\`\`

## Contributing

Please read the PR-DETAILS.md file for contribution guidelines and development standards.

## License

This project is licensed under the MIT License - see the LICENSE file for details.
