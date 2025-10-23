# Block-Lock

**Version:** 2.0

A production-ready decentralized vault system enabling users to store encrypted content that unlocks automatically after reaching a specified block height on the Stacks blockchain.

## Overview

Block-Lock is an advanced blockchain-based time-locked content storage smart contract that provides comprehensive vault management capabilities. Users can securely store content that remains locked until a predetermined block height is reached, ensuring time-based access control with complete transparency and auditability.

## Features

- **Time-Locked Storage**: Content remains encrypted and inaccessible until a specified block height
- **Ownership Management**: Transfer vault ownership to other principals
- **Flexible Lock Extensions**: Extend lock times before unlocking occurs
- **Access Logging**: Complete audit trail of all vault operations
- **Batch Operations Support**: Manage multiple vaults efficiently
- **Emergency Recovery**: Contract deployer can enable emergency mode for critical situations
- **Vault Destruction**: Securely destroy vaults and remove content
- **User Vault Tracking**: Track all vaults associated with each user
- **Access Statistics**: Monitor vault access counts and timestamps
- **Metadata Support**: Attach custom metadata to each vault

## Contract Constants

### Error Codes

- `ERR-NOT-AUTHORIZED (401)`: Caller lacks permission for the operation
- `ERR-VAULT-NOT-FOUND (404)`: Specified vault does not exist
- `ERR-VAULT-ALREADY-EXISTS (409)`: Vault ID already in use
- `ERR-VAULT-LOCKED (423)`: Vault has not reached unlock height
- `ERR-VAULT-ALREADY-UNLOCKED (208)`: Vault is already unlocked
- `ERR-INVALID-BLOCK-HEIGHT (400)`: Invalid block height parameter
- `ERR-INVALID-PARAMETERS (422)`: Invalid input parameters
- `ERR-TRANSFER-FAILED (500)`: Ownership transfer failed
- `ERR-VAULT-DESTROYED (410)`: Vault has been destroyed
- `ERR-CANNOT-EXTEND (405)`: Cannot extend an unlocked vault

## Data Structures

### Vaults Map

Stores all vault information:
- `owner`: Principal who owns the vault
- `created-at`: Block height when vault was created
- `unlock-height`: Block height when vault unlocks
- `content`: Encrypted content (max 500 characters)
- `is-unlocked`: Whether vault has been unlocked
- `is-destroyed`: Whether vault has been destroyed
- `access-count`: Number of times content was accessed
- `last-accessed`: Last block height when content was accessed
- `metadata`: Custom metadata (max 100 characters)

### User Vault List

Tracks up to 100 vault IDs per user for easy retrieval.

### Access Logs

Complete audit trail of all vault operations including:
- Accessor principal
- Access timestamp (block height)
- Action performed

## Public Functions

### create-vault

Creates a new time-locked vault.

```clarity
(create-vault (unlock-height uint) (content (string-utf8 500)) (metadata (string-utf8 100)))
```

**Parameters:**
- `unlock-height`: Block height when vault will unlock (must be future block)
- `content`: Content to store (1-500 characters)
- `metadata`: Optional metadata (max 100 characters)

**Returns:** Vault ID (uint)

**Requirements:**
- Unlock height must be greater than current block height
- Content must not be empty
- Metadata must not exceed 100 characters

### verify-and-unlock

Manually unlocks a vault that has reached its unlock height.

```clarity
(verify-and-unlock (vault-id uint))
```

**Parameters:**
- `vault-id`: ID of the vault to unlock

**Returns:** true on success

**Requirements:**
- Vault must exist and not be destroyed
- Current block height must be >= unlock height
- Vault must not already be unlocked

### auto-verify-and-retrieve

Automatically unlocks (if needed) and retrieves vault content in one operation.

```clarity
(auto-verify-and-retrieve (vault-id uint))
```

**Parameters:**
- `vault-id`: ID of the vault to retrieve

**Returns:** Vault content (string-utf8 500)

**Requirements:**
- Caller must be vault owner
- Vault must exist and not be destroyed
- Current block height must be >= unlock height

### retrieve-content

Retrieves content from an already unlocked vault.

```clarity
(retrieve-content (vault-id uint))
```

**Parameters:**
- `vault-id`: ID of the vault

**Returns:** Vault content (string-utf8 500)

**Requirements:**
- Caller must be vault owner
- Vault must be unlocked
- Vault must not be destroyed

### extend-lock-time

Extends the unlock time of a locked vault.

```clarity
(extend-lock-time (vault-id uint) (new-unlock-height uint))
```

**Parameters:**
- `vault-id`: ID of the vault
- `new-unlock-height`: New unlock height (must be greater than current)

**Returns:** true on success

**Requirements:**
- Caller must be vault owner
- Vault must not be unlocked or destroyed
- New unlock height must be greater than current unlock height and current block height

### transfer-ownership

Transfers vault ownership to another principal.

```clarity
(transfer-ownership (vault-id uint) (new-owner principal))
```

**Parameters:**
- `vault-id`: ID of the vault
- `new-owner`: Principal to transfer ownership to

**Returns:** true on success

**Requirements:**
- Caller must be current vault owner
- New owner must be different from current owner
- Vault must not be destroyed

### destroy-vault

Permanently destroys a vault and removes its content.

```clarity
(destroy-vault (vault-id uint))
```

**Parameters:**
- `vault-id`: ID of the vault

**Returns:** true on success

**Requirements:**
- Caller must be vault owner
- Vault must not already be destroyed

### emergency-unlock

Allows contract deployer to unlock any vault during emergency mode.

```clarity
(emergency-unlock (vault-id uint))
```

**Parameters:**
- `vault-id`: ID of the vault

**Returns:** true on success

**Requirements:**
- Caller must be contract deployer
- Emergency mode must be enabled
- Vault must not be destroyed

### toggle-emergency-mode

Enables or disables emergency mode.

```clarity
(toggle-emergency-mode)
```

**Returns:** Current emergency mode status (bool)

**Requirements:**
- Caller must be contract deployer

## Read-Only Functions

### get-vault-info

Retrieves detailed information about a vault (excluding content).

```clarity
(get-vault-info (vault-id uint))
```

**Returns:** Vault information tuple

### get-vault-content-preview

Returns vault content if unlocked, otherwise returns "[LOCKED]".

```clarity
(get-vault-content-preview (vault-id uint))
```

**Returns:** Content or locked indicator

### is-vault-ready

Checks if a vault is ready to be unlocked.

```clarity
(is-vault-ready (vault-id uint))
```

**Returns:** true if vault can be unlocked

### get-user-vaults

Retrieves all vault IDs owned by a user.

```clarity
(get-user-vaults (user principal))
```

**Returns:** List of vault IDs (max 100)

### get-vault-access-log

Retrieves a specific access log entry for a vault.

```clarity
(get-vault-access-log (vault-id uint) (log-index uint))
```

**Returns:** Access log entry or none

### get-total-access-logs

Returns the total number of access log entries for a vault.

```clarity
(get-total-access-logs (vault-id uint))
```

**Returns:** Count of access logs

### get-contract-stats

Retrieves overall contract statistics.

```clarity
(get-contract-stats)
```

**Returns:** Statistics tuple containing:
- `total-vaults`: Total vaults created
- `next-vault-id`: Next available vault ID
- `emergency-mode`: Current emergency mode status
- `current-block`: Current block height

### blocks-until-unlock

Calculates remaining blocks until a vault unlocks.

```clarity
(blocks-until-unlock (vault-id uint))
```

**Returns:** Number of blocks remaining (0 if already unlocked)

### can-access-vault

Checks if a user can access a specific vault.

```clarity
(can-access-vault (vault-id uint) (user principal))
```

**Returns:** true if user is owner and vault is unlocked and not destroyed