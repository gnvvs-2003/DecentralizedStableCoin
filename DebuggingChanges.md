# Invariant Test Debugging & Fixes

This document summarizes the changes made to fix the "zero values" issue in the invariant tests. 

## 1. Invariant Test Configuration
**File:** [Invariants.t.sol](file:///home/ubuntu/defi/test/fuzz/Invariants.t.sol)

### Problem
The fuzzer was not actually running any transactions because the test contract wasn't properly configured for Foundry's invariant testing framework.

### Changes
* **Inheritance**: Added `StdInvariant` to the contract definition.
* **Target Contract**: Changed `targetContract` from `engine` to `handler`. The engine's functions require specific state (like approvals and collateral) that a random fuzzer sender doesn't have. The handler manages these prerequisites.
* **Naming Convention**: Renamed the test function to start with `invariant_`. Foundry only recognizes functions starting with `invariant_` as invariant tests; `test__` is for regular tests.

### Code Comparison
````carousel
```solidity
// BEFORE
contract Invariants is Test {
    function setUp() external {
        // ...
        targetContract(address(engine));
    }

    function test__Invariant__ProtocolCollateralValueMustBeGreaterThanDSscTotalSupply() public view {
        // ...
    }
}
```
<!-- slide -->
```solidity
// AFTER
contract Invariants is Test, StdInvariant {
    function setUp() external {
        // ...
        targetContract(address(handler));
    }

    function invariant_ProtocolCollateralValueMustBeGreaterThanDSscTotalSupply() public view {
        // ...
    }
}
```
````

---

## 2. Handler Logic Improvements
**File:** [Handler.t.sol](file:///home/ubuntu/defi/test/fuzz/Handler.t.sol)

### Problem 1: `mintDsc` Underflow & Random Senders
The original `mintDsc` would underflow if `collateralValueInUsd / 2 < totalDscMinted`. Since `msg.sender` was random, they usually had 0 collateral, leading to immediate reverts.

### Solution
* **User Tracking**: Created a `usersWithCollateral` array. When a user deposits, they are added to this list.
* **Seeded Senders**: `mintDsc` now takes an `addressSeed` to pick a sender from the `usersWithCollateral` list.
* **Signed Math**: Used `int256` to calculate `maxDscAvailableToMint` to safely handle negative results without reverting.

### Code Comparison (`mintDsc`)
````carousel
```solidity
// BEFORE
function mintDsc(uint256 amount) public {
    (uint256 totalDscMinted, uint256 collateralValueInUsd) = engine.getAccountInformation(msg.sender);
    uint256 maxDscAvailableToMint = (collateralValueInUsd/2) - totalDscMinted; // Underflow risk
    if(maxDscAvailableToMint < 0) { return; } // Logic error (uint can't be < 0)
    // ...
}
```
<!-- slide -->
```solidity
// AFTER
function mintDsc(uint256 amount, uint256 addressSeed) public {
    if (usersWithCollateral.length == 0) { return; }
    address sender = usersWithCollateral[addressSeed % usersWithCollateral.length];
    (uint256 totalDscMinted, uint256 collateralValueInUsd) = engine.getAccountInformation(sender);
    int256 maxDscAvailableToMint = (int256(collateralValueInUsd) / 2) - int256(totalDscMinted);
    if (maxDscAvailableToMint <= 0) { return; } // Safe check
    // ...
}
```
````

### Problem 2: `redeemCollateral` Health Factor Reverts
The fuzzer was trying to redeem more collateral than allowed by the user's debt, causing a `DSCEngine__HealthFactorIsBroken` revert. It also had swapped arguments in `getCollateralBalanceOfUser`.

### Solution
* **Health Factor Check**: Added logic to calculate the "safe" amount of collateral that can be redeemed without dropping the health factor below 1.
* **Argument Fix**: Corrected the order of `user, token` in `getCollateralBalanceOfUser`.
* **Prank**: Added `vm.prank(sender)` to ensure the engine correctly identifies the caller.

### Code Comparison (`redeemCollateral`)
````carousel
```solidity
// BEFORE
function redeemCollateral(uint256 collateralSeed,uint256 amountCollateral) public {
    ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);
    uint256 maxCollateralToRedeem = engine.getCollateralBalanceOfUser(address(collateral), msg.sender);
    amountCollateral = bound(amountCollateral, 0, maxCollateralToRedeem);
    engine.redeemCollateral(address(collateral), amountCollateral);
}
```
<!-- slide -->
```solidity
// AFTER
function redeemCollateral(uint256 collateralSeed, uint256 amountCollateral, uint256 addressSeed) public {
    address sender = usersWithCollateral[addressSeed % usersWithCollateral.length];
    // ... logic to calculate maxUsdToRedeem safely ...
    uint256 maxCollateralToRedeemSafe = engine.getTokenAmountFromUsd(address(collateral), uint256(maxUsdToRedeem));
    amountCollateral = bound(amountCollateral, 0, maxCollateralToRedeemSafe);
    vm.prank(sender);
    engine.redeemCollateral(address(collateral), amountCollateral);
}
```
````

---

## 3. Global Constants
**File:** [Handler.t.sol](file:///home/ubuntu/defi/test/fuzz/Handler.t.sol)

### Problem
`MAX_DEPOSIT_SIZE` was set to `type(uint256).max`. When converting this massive amount to USD value, it would cause arithmetic overflows because the price multiplication would exceed 256 bits.

### Solution
Bounded `MAX_DEPOSIT_SIZE` to a reasonable `10 ether`.

```diff
- uint256 public constant MAX_DEPOSIT_SIZE = type(uint256).max;
+ uint256 public constant MAX_DEPOSIT_SIZE = 10 ether;
```

---

## Final Verification Result
After these changes, the logs confirm non-zero values and successful handler calls:

```
  wethValue 136463410876652652846000
  wbtcValue 537013005641501529260000
  totalSupply 120593278532853954520181
  Times mint called :  49
```
