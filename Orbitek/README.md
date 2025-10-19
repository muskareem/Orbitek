# Orbitek - Interstellar Mining Protocol

A decentralized space mining and resource extraction protocol built on the Stacks blockchain. SpaceForge enables users to deploy mining rigs to asteroid belts, extract cosmic resources, and manage interstellar mining operations.

## Overview

Orbitek simulates a space mining economy where:
- A **Station Commander** manages the space station and discovers new asteroid belts
- **Miners** deploy rigs to asteroids by staking STX as fuel
- Resources are extracted over time based on fuel investment and asteroid properties
- Miners can recall their rigs and claim extracted resources

## Key Features

- **Asteroid Discovery**: Commander can discover and configure new mineable asteroid belts
- **Mining Rig Deployment**: Stake STX to deploy mining rigs to specific asteroids
- **Passive Resource Generation**: Earn resources over time based on your fuel investment
- **Flexible Extraction**: Extract accumulated resources at any time
- **Rig Recall**: Retrieve your staked fuel after the orbital duration completes
- **Station Management**: Commander controls operational status and resource stockpiles

## Smart Contract Architecture

### Data Structures

#### Asteroid Belts
Each asteroid belt contains:
- `mineral-type`: Type of mineral (e.g., "Platinum", "Titanium")
- `extraction-yield`: Base yield rate for resource generation
- `min-fuel-cost`: Minimum STX required to deploy a rig
- `orbit-duration`: Blocks required before rig can be recalled
- `total-extracted`: Total fuel currently invested in this asteroid
- `minable`: Whether the asteroid accepts new mining rigs

#### Mining Rigs
Each deployed rig tracks:
- `fuel-invested`: Amount of STX staked
- `deployment-time`: Block height when rig was deployed
- `last-extraction`: Block height of last resource extraction
- `resources-mined`: Total resources accumulated

### Station Variables
- `station-commander`: Principal address of the station operator
- `station-operational`: Operating status (false = operational, true = offline)
- `station-vault`: Total STX held in mining contracts
- `resource-stockpile`: Available resources for miner extraction

## Functions Reference

### Read-Only Functions

#### `get-station-commander`
Returns the current station commander's principal address.

#### `is-station-offline`
Returns the operational status of the station.

#### `get-asteroid-info (asteroid-id uint)`
Returns complete information about a specific asteroid belt.

#### `get-mining-rig (miner principal) (asteroid-id uint)`
Returns mining rig information for a specific miner and asteroid.

#### `calculate-extractable-resources (miner principal) (asteroid-id uint)`
Calculates currently available resources for extraction based on time elapsed and fuel invested.

**Formula**: `(fuel × extraction-yield × blocks-elapsed) / 52,560`

The divisor 52,560 represents approximate annual blocks (~1 year at 10-minute block times).

#### `get-total-asteroids`
Returns the total number of discovered asteroids.

#### `get-station-vault`
Returns total STX held in the station vault.

#### `get-resource-stockpile`
Returns available resources in the stockpile for extraction.

### Public Functions (Commander Only)

#### `discover-asteroid`
```clarity
(discover-asteroid 
  (mineral-type (string-ascii 32))
  (extraction-yield uint)
  (min-fuel-cost uint)
  (orbit-duration uint))
```
Creates a new mineable asteroid belt. Only callable by station commander when station is operational.

**Parameters**:
- `mineral-type`: Name/type of the mineral resource
- `extraction-yield`: Yield multiplier for resource generation
- `min-fuel-cost`: Minimum STX required to mine
- `orbit-duration`: Blocks before rig can be recalled

#### `replenish-stockpile (amount uint)`
Commander deposits STX to replenish the resource stockpile for miner extractions.

#### `update-asteroid (asteroid-id uint) (extraction-yield uint) (minable bool)`
Updates an asteroid's extraction yield and minable status.

#### `toggle-station-status`
Toggles station between operational and offline status.

#### `transfer-command (new-commander principal)`
Transfers station command to a new principal.

#### `emergency-evacuation (amount uint)`
Allows commander to withdraw funds from station vault for emergencies or upgrades.

### Public Functions (All Users)

#### `deploy-rig (asteroid-id uint) (fuel uint)`
Deploy a mining rig to an asteroid by staking STX.

**Requirements**:
- Station must be operational
- Asteroid must be minable
- Fuel must meet minimum requirement
- User must have sufficient STX balance
- User cannot have existing rig on this asteroid

**Process**:
1. Transfers STX from miner to contract
2. Updates station vault
3. Creates mining rig record
4. Updates asteroid's total extracted amount

#### `recall-rig (asteroid-id uint)`
Retrieve your mining rig and recover staked fuel after orbit duration completes.

**Requirements**:
- Must have an active rig on the asteroid
- Orbit duration must be complete
- Station must be operational

**Process**:
1. Extracts any pending resources
2. Returns staked fuel to miner
3. Updates station vault and asteroid totals
4. Removes rig record

#### `extract-resources (asteroid-id uint)`
Extract accumulated resources from your mining rig.

**Requirements**:
- Must have an active rig
- Must have resources to extract
- Sufficient resources in station stockpile

**Process**:
1. Calculates total extractable resources
2. Transfers resources (STX) to miner
3. Updates resource stockpile
4. Resets miner's resource counter and updates last extraction time

## Economic Model

### Resource Generation
Resources accumulate based on:
- **Fuel Investment**: More STX staked = more resources generated
- **Time**: Resources accrue per block
- **Extraction Yield**: Asteroid-specific multiplier
- **Annual Rate**: Normalized to ~52,560 blocks per year

### Example Calculation
If you stake 1,000 STX on an asteroid with 100 yield for 5,256 blocks (~36.5 days):
```
Resources = (1000 × 100 × 5256) / 52,560 = 10,000 units
```

### Stockpile Mechanics
- Commander must maintain adequate stockpile for extractions
- Miners can only extract up to available stockpile amount
- Stockpile is replenished by commander deposits

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u300 | `err-commander-only` | Action requires commander privileges |
| u301 | `err-not-authorized` | Caller not authorized |
| u302 | `err-insufficient-fuel` | Not enough STX for operation |
| u303 | `err-invalid-fuel` | Invalid fuel amount (must be > 0) |
| u304 | `err-asteroid-not-found` | Asteroid ID doesn't exist |
| u305 | `err-already-mining` | Already have rig on this asteroid |
| u306 | `err-not-mining` | No active mining rig found |
| u307 | `err-invalid-asteroid` | Asteroid not minable |
| u308 | `err-station-offline` | Station is offline |
| u309 | `err-invalid-orbit` | Invalid orbit parameters |
| u310 | `err-extraction-incomplete` | Orbit duration not complete |

## Usage Examples

### For Miners

**1. Check available asteroids**
```clarity
(contract-call? .spaceforge get-total-asteroids)
(contract-call? .spaceforge get-asteroid-info u1)
```

**2. Deploy a mining rig**
```clarity
;; Stake 1000 STX to asteroid #1
(contract-call? .spaceforge deploy-rig u1 u1000)
```

**3. Check your mining progress**
```clarity
(contract-call? .spaceforge get-mining-rig tx-sender u1)
(contract-call? .spaceforge calculate-extractable-resources tx-sender u1)
```

**4. Extract resources**
```clarity
(contract-call? .spaceforge extract-resources u1)
```

**5. Recall your rig**
```clarity
;; After orbit duration completes
(contract-call? .spaceforge recall-rig u1)
```

### For Station Commander

**1. Discover new asteroid**
```clarity
(contract-call? .spaceforge discover-asteroid "Platinum" u100 u500 u1000)
```

**2. Replenish stockpile**
```clarity
(contract-call? .spaceforge replenish-stockpile u10000)
```

**3. Update asteroid settings**
```clarity
(contract-call? .spaceforge update-asteroid u1 u150 true)
```

**4. Toggle station status**
```clarity
(contract-call? .spaceforge toggle-station-status)
```

## Security Considerations

1. **Station Operational Logic**: Note that `station-operational` uses inverted logic (false = operational)
2. **Stockpile Management**: Commander must maintain adequate stockpile for miner extractions
3. **Orbit Duration**: Miners cannot recall rigs until orbit duration completes
4. **Single Rig Limit**: Each miner can only have one rig per asteroid
5. **Commander Powers**: Station commander has significant control; choose carefully

## Deployment Checklist

- [ ] Deploy contract to Stacks blockchain
- [ ] Verify station commander address
- [ ] Set initial station status to operational (`station-operational = false`)
- [ ] Discover initial asteroid belts
- [ ] Replenish resource stockpile
- [ ] Announce asteroid details to miners
- [ ] Monitor stockpile levels regularly

## Development & Testing

### Testing Scenarios
1. Asteroid discovery and configuration
2. Miner rig deployment with various fuel amounts
3. Resource calculation over time
4. Extraction with sufficient/insufficient stockpile
5. Rig recall before/after orbit completion
6. Commander privilege functions
7. Emergency evacuation scenarios

### Future Enhancements
- Multi-resource types (not just STX)
- Miner marketplace for trading resources
- Rig upgrades and efficiency improvements
- Dynamic yield based on asteroid depletion
- Team/guild mining operations
- Reputation system for miners