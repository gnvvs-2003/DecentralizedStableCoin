# Stablecoin

Stable coin is a crypto token whose buying power does not change wildly like BTC or ETH.

Need of stable coins
1. Store value : doesnot randomly crash
2. Unit of account : easy to price things or goods in crypto
3. Medium of exchange : easy to transfer

Stable coins are cash layer of crypto 

# Types of stable coins
1. Relative stable coins : something is only stable relative to something else their value is determined by something else(asset or currency) like USD
Example : USDC, Tether
    a. pegged 
    b. anchored

2. Stability method : This mechanism keeps the assets value stable by burning and minting in a specific way 
    a. Governed : Centralized and controlled
    b. Algorithmic : Decentralized and controlled by code

![alt text](image.png)

Algorithmic Stablecoins use a transparent math equation or autonomously executed code to mint and burn tokens

Governed Stablecoins mint and burn tokens via human interaction/decision

3. Collateral Type : What assets back the stablecoin
    a. Exogeneous : Collateral which originates from outside of a protocol
    b. Endogeneous : Collateral which originates from inside of a protocol

If the stablecoin fails, does the underlying collateral also fail?

Yes == Endogenous

No == Exogenous

Example working of DAI(Pegged+ALgorithmic+Exogeneous)
User deposits collateral (ETH) -> Value equivalent to collateral is minted to user (in DAI) -> minted value < deposited collateral for over collateralized ->When user wants to redeem the collateral -> user pays back DAI -> collateral is returned to user -> DAI is burned

# TASK

Our Stable coin will be 
Relative stability w.r.t USD
chainlink price feed 
stability mechanism : burn+mint (Handled by `DSCEngine.sol`)
collateral : exogeneous (wETH,wBTC)

For collateral the protocol accepts wrapped BTC and wrapped ETH (ERC20 equivalent tokens)



# Contracts structure
spdx
libs
imports
contract
struct
constants
immutables 
private variables 
public variables 
constructor
modifiers
external payable functions
external pure functions
external view functions
public payable functions
public pure functions
public view functions
internal functions
fallback function
receive function
events 
errors
