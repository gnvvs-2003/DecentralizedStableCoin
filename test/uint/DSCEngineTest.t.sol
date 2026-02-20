// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";

import {ERC20Mock} from "lib/openzeppelin-contracts/contracts/mocks/token/ERC20Mock.sol";

import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";

contract DSCEngineTest is Test {
    DeployDSC deployer;
    DSCEngine engine;
    DecentralizedStableCoin dsc;
    HelperConfig config;

    address weth;
    address ethUsdPriceFeed;
    address btcUsdPriceFeed;
    address wbtc;

    address public user = makeAddr("USER");
    uint256 public constant AMOUNT_COLLATERAL = 10 ether;
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;

    address[] public tokenAddresses;
    address[] public feedAddresses;

    // setup external function
    function setUp() external {
        deployer = new DeployDSC();
        (dsc, engine, config) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth, wbtc,) = config.activeNetworkConfig();
        ERC20Mock(weth).mint(user, STARTING_ERC20_BALANCE);
    }

    // tests
    function test__revertIfTokenAddressesAndPriceFeedAddressesNotEqualLength() external {
        tokenAddresses.push(weth);
        feedAddresses.push(ethUsdPriceFeed);
        feedAddresses.push(btcUsdPriceFeed);
        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeEqualLength.selector);
        new DSCEngine(tokenAddresses, feedAddresses, address(dsc));
    }

    function test__getUsdValue() external {
        uint256 ethAmount = 15e18;
        uint256 expectedEthAmountInUsd = 30000e18;
        uint256 actualEthAmountInUsd = engine.getUsdValue(weth, ethAmount);
        assert(expectedEthAmountInUsd == actualEthAmountInUsd);
    }

    function test__revertIfCollateralIsZero() external {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(engine), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__AmountMustBeGreaterThanZero.selector);
        engine.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function test__depositCollateral() external {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(engine), AMOUNT_COLLATERAL);
        engine.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function test__revertIfCollateralTokenNotSupported() external {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(engine), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__TokenNotAllowed.selector);
        engine.depositCollateral(address(0), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function test__passIfCollateralTokenIsSupported() external {
        address tokenCollateral = weth;
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(engine), AMOUNT_COLLATERAL);
        engine.depositCollateral(tokenCollateral, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function test__initialAndFinalDscAfterBurning() external {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(engine), AMOUNT_COLLATERAL);
        engine.depositCollateral(weth, AMOUNT_COLLATERAL);
        uint256 intialDscOfUser = 0;
        uint256 amountToBeMinted = AMOUNT_COLLATERAL / 3;
        uint256 amountToBeMintedInUSD = engine.getUsdValue(weth, amountToBeMinted);
        engine.mintDsc(amountToBeMintedInUSD);
        uint256 finalDscOfUser = engine.getUserDsc(user);
        assert(amountToBeMintedInUSD == (finalDscOfUser - intialDscOfUser));
    }
}
