# Decentralized Proxy Accountability Protocol

## Overview

The Decentralized Proxy Accountability Protocol is a trustless smart contract system built on the Stacks blockchain that enables community-driven accountability for proxy voting behavior. It allows users to report malicious or improper proxy voting actions, submit evidence, and have disputes resolved through an arbitration system while maintaining transparent reputation scores.

## Features

- **Staked Dispute Reporting**: Users can report proxy misconduct by staking STX tokens
- **Evidence Submission**: Multiple pieces of evidence can be attached to disputes
- **Arbitration System**: Authorized arbitrators resolve disputes
- **Reputation Tracking**: Automated reputation scoring for proxy addresses
- **Duplicate Prevention**: Prevents duplicate reports for the same incident
- **Reward Mechanism**: Valid dispute reporters receive their stake back plus a reward

## Contract Constants

### Error Codes

- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-DISPUTE-RECORD-NOT-FOUND (u101)`: Dispute ID does not exist
- `ERR-DISPUTE-ALREADY-FINALIZED (u102)`: Dispute has already been resolved
- `ERR-INVALID-DISPUTE-STATE (u103)`: Dispute is in invalid state for operation
- `ERR-INSUFFICIENT-STAKE-AMOUNT (u104)`: Stake amount below minimum requirement
- `ERR-DUPLICATE-DISPUTE-REPORT (u105)`: Duplicate report for same incident
- `ERR-CANNOT-REPORT-SELF (u106)`: Cannot report yourself as a proxy
- `ERR-INVALID-PROPOSAL-REFERENCE (u107)`: Invalid proposal ID
- `ERR-INVALID-INPUT (u108)`: Invalid input parameter
- `ERR-EMPTY-DESCRIPTION (u109)`: Description field is empty
- `ERR-EMPTY-EVIDENCE (u110)`: Evidence field is empty
- `ERR-INVALID-ADDRESS (u111)`: Invalid principal address

### Configuration

- `minimum-stake-required`: 1,000,000 micro-STX (1 STX)
- `reporter-reward-basis-points`: 500 (5% reward for valid disputes)

## Data Structures

### Dispute Records

Each dispute contains:
- Reporter and accused proxy addresses
- Related proposal ID
- Dispute description (max 500 characters)
- Staked amount
- Current status (pending, resolved-valid, resolved-invalid)
- Resolution notes
- Timestamps for creation and resolution
- Resolving arbitrator address

### Reputation Scores

Tracked per proxy address:
- Total disputes filed against proxy
- Number of upheld disputes
- Accountability rating (0-1000, where 1000 is best)

### Supporting Evidence

Each evidence record includes:
- Evidence submitter address
- Content hash (32-byte buffer)
- Evidence category
- Submission timestamp

## Public Functions

### submit-proxy-dispute

Submit a new dispute against a proxy voter.

**Parameters:**
- `accused-proxy`: Principal address of the proxy being reported
- `related-proposal-id`: ID of the proposal related to the dispute
- `dispute-description`: Description of the misconduct (max 500 chars)
- `staked-amount`: Amount of STX to stake (minimum 1 STX)

**Returns:** Dispute ID (uint)

**Requirements:**
- Stake must be at least 1 STX
- Cannot report yourself
- Cannot submit duplicate reports
- Valid proposal ID required
- Non-empty description required

### attach-supporting-evidence

Add evidence to an existing pending dispute.

**Parameters:**
- `dispute-id`: ID of the dispute
- `content-hash`: 32-byte hash of the evidence content
- `evidence-category`: Category label for the evidence (max 50 chars)

**Returns:** Evidence sequence number (uint)

**Requirements:**
- Dispute must exist and be in pending status
- Content hash must be non-zero
- Category must be non-empty

### finalize-dispute-resolution

Resolve a dispute as valid or invalid (arbitrator only).

**Parameters:**
- `dispute-id`: ID of the dispute to resolve
- `dispute-is-valid`: Boolean indicating if dispute is upheld
- `resolution-notes`: Explanation of the resolution (max 500 chars)

**Returns:** Success boolean

**Requirements:**
- Must be primary arbitrator or authorized arbitrator
- Dispute must be in pending status
- Non-empty resolution notes required

**Effects:**
- Valid disputes: Reporter receives stake back plus 5% reward
- Invalid disputes: Stake is forfeited
- Updates proxy reputation scores

### update-primary-arbitrator

Change the primary arbitrator address (contract owner only).

**Parameters:**
- `new-arbitrator-address`: Principal address of new primary arbitrator

**Returns:** Success boolean

**Requirements:**
- Must be called by contract owner
- New arbitrator cannot be contract owner
- Valid principal address required

## Read-Only Functions

### retrieve-dispute-details

Get full details of a specific dispute.

**Parameters:**
- `dispute-id`: ID of the dispute

**Returns:** Optional dispute record

### retrieve-proxy-reputation

Get reputation score for a proxy address.

**Parameters:**
- `proxy-wallet`: Principal address of the proxy

**Returns:** Reputation record (defaults to perfect score if no disputes)

### verify-arbitrator-status

Check if an address is an authorized arbitrator.

**Parameters:**
- `user-address`: Principal address to check

**Returns:** Boolean

### retrieve-evidence-details

Get details of a specific piece of evidence.

**Parameters:**
- `dispute-id`: ID of the dispute
- `evidence-sequence`: Sequence number of the evidence

**Returns:** Optional evidence record

### get-total-disputes-count

Get the total number of disputes filed.

**Returns:** Total dispute count (uint)

### check-existing-dispute-report

Check if a specific dispute report already exists.

**Parameters:**
- `reporting-party`: Reporter address
- `accused-proxy`: Accused proxy address
- `related-proposal-id`: Proposal ID

**Returns:** Boolean

### get-contract-stx-balance

Get the contract's current STX balance.

**Returns:** Balance in micro-STX (uint)