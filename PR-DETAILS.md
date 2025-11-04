# Permission Architecture Implementation

## Overview

This PR introduces the core smart contract system for the Repo-Permission-Escher-Staircase project, implementing paradoxical permission patterns inspired by M.C. Escher's impossible geometries.

## Changes

### New Contracts

#### reviewer-matrix-inverter.clar (310 lines)
Implements inverse permission logic where reviewers cannot see the repositories they review:

**Key Features:**
- Repository registration with visibility levels
- Access control that makes users ineligible for reviewer roles
- Reviewer assignment with inverse permission verification
- Review submission with access prohibition checks
- Permission dependency chains between users
- Visibility matrix tracking across all users

**Public Functions:**
- `register-repository` - Create new repos with visibility settings
- `grant-access` - Give users view access (removes reviewer eligibility)
- `assign-reviewer` - Assign reviewers who lack repo access
- `submit-review` - Submit reviews with inverse permission validation
- `create-dependency` - Establish circular permission dependencies

**Read-Only Functions:**
- `get-repository`, `has-access`, `is-reviewer`
- `verify-inverse-permission` - Confirms reviewer lacks access
- `get-review`, `get-reviewer-pool`
- `get-visibility-matrix`, `get-dependency`, `get-stats`

#### team-shadow-splitter.clar (437 lines)
Creates subteams with overlapping members that never truly intersect:

**Key Features:**
- Primary team creation and management
- Shadow team generation with multi-level depth
- Paradoxical overlap zones where teams "intersect" without meeting
- Member registry tracking across dimensions
- Permission inheritance chains
- Subteam relationship hierarchies

**Public Functions:**
- `create-team` - Initialize primary teams
- `add-team-member` - Add members to primary dimension
- `create-shadow-team` - Generate shadow overlays up to 5 levels deep
- `add-shadow-member` - Create overlapping memberships
- `create-overlap-zone` - Define paradoxical intersections
- `set-permission-inheritance` - Establish inheritance paths
- `create-subteam-relation` - Link parent-child teams

**Read-Only Functions:**
- `get-team`, `is-team-member`, `get-shadow-team`
- `is-shadow-member`, `get-overlap-zone`
- `get-member-info`, `has-paradox-overlap`
- `get-permission-inheritance`, `get-subteam-relation`, `get-stats`

## Technical Implementation

### Data Structures

**reviewer-matrix-inverter:**
- Maps for repositories, access control, reviewer assignments
- Review records with inverse verification
- Reviewer pools with size limits (max 50)
- Visibility matrices for all users
- Permission dependency chains

**team-shadow-splitter:**
- Team hierarchies with shadow overlays
- Multi-dimensional membership tracking
- Overlap zones with paradox levels
- Member registries across all dimensions
- Permission inheritance paths
- Subteam relation graphs

### Security & Validation

Both contracts implement:
- Owner-only functions with proper authorization
- Active status checks before operations
- Capacity limits (50 reviewers, 100 team members)
- Inverse permission verification
- Shadow depth constraints (max 5 levels)
- Overlap validation to prevent direct intersections

### Error Handling

Comprehensive error constants covering:
- Authorization failures
- Resource not found
- Capacity limits
- Invalid states
- Permission violations
- Hierarchy conflicts

## Testing

Both contracts pass `clarinet check` with valid syntax. Generated test scaffolding in:
- `tests/reviewer-matrix-inverter.test.ts`
- `tests/team-shadow-splitter.test.ts`

## Design Philosophy

This implementation explores circular permission patterns where:
1. Reviewers can evaluate code they cannot view
2. Teams overlap in membership but never truly intersect
3. Permission chains create mutual dependencies
4. Shadow dimensions add layers to team structures

The system demonstrates that access control can be both functional and deliberately complex, creating scenarios where permissions exist in states of productive paradox.

## Configuration Updates

- Updated `Clarinet.toml` with both contract definitions
- Test files generated for future unit testing
- Package configuration remains unchanged

## Files Changed

- `contracts/reviewer-matrix-inverter.clar` (new)
- `contracts/team-shadow-splitter.clar` (new)
- `tests/reviewer-matrix-inverter.test.ts` (new)
- `tests/team-shadow-splitter.test.ts` (new)
- `Clarinet.toml` (updated)

## Next Steps

- Write comprehensive unit tests
- Deploy to testnet for integration testing
- Document edge cases and circular dependency limits
- Add example usage scripts

## Notes

- All functions follow Clarity best practices
- No cross-contract calls or trait usage
- Pure Clarity implementation without external dependencies
- Contracts are logically complete and ready for testing
