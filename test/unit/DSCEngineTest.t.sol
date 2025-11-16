//SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";

import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";
import {console} from "forge-std/console.sol";

contract DSCEngineTest is Test {
    DeployDSC deployer;
    DecentralizedStableCoin dsc;
    DSCEngine dsce;
    HelperConfig config;
    address ethUsdPriceFeed;
    address weth;
    address public USER = address(1);
    address public LIQUIDATOR = address(2);
    uint256 public constant AMOUNT_COLLATERAL = 10 ether;
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;

    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, config) = deployer.run();

        // Get the config that was used in deployer.run()
        (ethUsdPriceFeed,, weth,,) = config.activeNetworkConfig();

        ERC20Mock(weth).mint(USER, STARTING_ERC20_BALANCE);
        ERC20Mock(weth).mint(LIQUIDATOR, STARTING_ERC20_BALANCE);
    }

    ////////////////////////////////////
    /////Constructor Tests //////////
    //////////////////////////////////

    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    function testReverIfTokenLengthDoesNotMatchPriceFeedLength() public {
        tokenAddresses.push(weth);
        priceFeedAddresses.push(ethUsdPriceFeed);
        priceFeedAddresses.push(address(0x1234));

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressLengthAndPriceFeedAddressLengthMismatch.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
    }

    //////////////////////////////////
    ////// Price Feed Tests //////////
    //////////////////////////////////

    function testGetUsdValue() public {
        uint256 ethAmount = 15e18;
        //15e18 wei = 15 ETH
        // into 2000 USD/ETH = 30,000 USD
        uint256 expectedUsdValue = 30000e18;
        uint256 actualUsdValue = dsce.getUsdValue(weth, ethAmount);
        assertEq(expectedUsdValue, actualUsdValue);
    }

    function testGetTokenAmountFromUsd() public {
        uint256 usdAmount = 100 ether;
        // 100 USD / (2000 USD/ETH) = .05 ETH
        uint256 expectedTokenAmount = 0.05 ether;
        uint256 actualTokenAmount = dsce.getTokenAmountFromUsd(weth, usdAmount);
        assertEq(expectedTokenAmount, actualTokenAmount);
    }

    //////////////////////////////////
    ////// depositCollateral Tests //////////
    //////////////////////////////////

    function testIfCollateralIsZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRevertWithUnapprovedCollateral() public {
        ERC20Mock unapproved = new ERC20Mock("Unapproved Token", "UTK", USER, AMOUNT_COLLATERAL);
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__TokenNotAllowed.selector);
        dsce.depositCollateral(address(unapproved), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    modifier depositedCollateral(){
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    function testCanDepositCollateralAndGetAccountInfo() public depositedCollateral{
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(USER);
        uint256 expectedTokenMinted = 0;
        uint256 expectedCollateralValue = dsce.getTokenAmountFromUsd(weth, collateralValueInUsd);
        assertEq(expectedTokenMinted, totalDscMinted);
        assertEq(expectedCollateralValue, AMOUNT_COLLATERAL);
    }

    function testMintedDscAfterDepositCollateral() public depositedCollateral{
        uint256 amountDscToMint = 50 * 10e18;
        uint256 initialHealthFactor = dsce.getHealthFactor(USER);
        console.log(initialHealthFactor);   
        vm.startPrank(USER);
        dsce.mintDsc(amountDscToMint);
        vm.stopPrank();
        (uint256 totalDscMinted, ) = dsce.getAccountInformation(USER);
        
        assertEq(amountDscToMint, totalDscMinted);
    }

    function testHealthFactorBreakingAfterMint() public depositedCollateral(){
        uint256 amountDscToMint = 50000 * 10e18;
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__BreaksHealthFactor.selector);
        dsce.mintDsc(amountDscToMint);
        vm.stopPrank();
    }

    //////////////////////////////////////////////
    ///////////Redeem Collateral Tests ////////////
    //////////////////////////////////////////////

    function testCanRedeemCollateral() public depositedCollateral{
        vm.startPrank(USER);
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();

        ( , uint256 collateralValueInUsd) = dsce.getAccountInformation(USER);
        assertEq(collateralValueInUsd, 0);
    }

    function testRevertIfHealthFactorBreaksOnRedeem() public depositedCollateral{
        uint256 amountDscToMint = 100 ether; 
        
        vm.startPrank(USER);
        dsce.mintDsc(amountDscToMint); // Mint first
        
        // Simulate ETH price drop to $1000
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(int256(1000e8));
        
        vm.expectRevert(DSCEngine.DSCEngine__BreaksHealthFactor.selector);
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL); // Now this should revert
        vm.stopPrank();
    }

    modifier depositedAndMintedDsc() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        dsce.mintDsc(50 * 10e18);
        vm.stopPrank();
        _;
    }

    function testRedeemCollateralZeroAmount() public depositedCollateral {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.redeemCollateral(weth, 0);
        vm.stopPrank();
    }

    function testMintDscZeroAmount() public depositedCollateral {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.mintDsc(0);
        vm.stopPrank();
    }

    function testRedeemCollateralAndBurnDsc() public depositedAndMintedDsc(){
        // testing the redeemCollateralForDsc function
        vm.startPrank(USER);
        uint256 amountToRedeem = 5 ether;
        uint256 amountDscToBurn = dsce.getTokenAmountFromUsd(weth, dsce.getUsdValue(weth, amountToRedeem));
        dsc.approve(address(dsce), amountDscToBurn);
        dsce.redeemCollateralForDsc(weth, amountToRedeem, amountDscToBurn);
        vm.stopPrank();

        ( , uint256 collateralValueInUsd) = dsce.getAccountInformation(USER);
        uint256 expectedCollateralValue = dsce.getUsdValue(weth, AMOUNT_COLLATERAL - amountToRedeem);
        assertEq(collateralValueInUsd, expectedCollateralValue);
    }

    //////////////////////////////////////////////
    ///////////Liquidation Tests /////////////////
    //////////////////////////////////////////////

    function testLiquidationRevertsIfHealthFactorOk() public depositedCollateral {
        vm.startPrank(USER);
        dsce.mintDsc(100 ether); // Mint small amount, health factor ok
        vm.stopPrank();

        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        dsce.mintDsc(100 ether); // Give liquidator DSC to burn
        vm.expectRevert(DSCEngine.DSCEngine_HealthFactorOk.selector);
        dsce.liquidate(weth, USER, 50 ether);
        vm.stopPrank();
    }

    function testLiquidationRevertsIfZeroDebt() public depositedCollateral {
        vm.startPrank(USER);
        dsce.mintDsc(100 ether);
        // Drop price to break health factor
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(int256(1000e8));
        vm.stopPrank();

        vm.startPrank(LIQUIDATOR);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.liquidate(weth, USER, 0);
        vm.stopPrank();
    }

    function testLiquidationWorks() public depositedCollateral {
        vm.startPrank(USER);
        dsce.mintDsc(3000 ether); // 3000 DSC to break health factor after price drop
        vm.stopPrank();

        // Drop price to $500, collateral now $5,000, health factor = (5000 * 0.5) / 3000 ≈ 0.83 < 1
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(int256(500e8));

        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        dsce.mintDsc(1000 ether); // Liquidator has DSC
        dsc.approve(address(dsce), 1000 ether); // Approve DSCEngine to spend DSC

        uint256 debtToCover = 1000 ether; // Cover 1000 DSC
        uint256 startingUserHealthFactor = dsce.getHealthFactor(USER);
        uint256 startingLiquidatorBalance = ERC20Mock(weth).balanceOf(LIQUIDATOR);

        dsce.liquidate(weth, USER, debtToCover);

        uint256 endingUserHealthFactor = dsce.getHealthFactor(USER);
        uint256 endingLiquidatorBalance = ERC20Mock(weth).balanceOf(LIQUIDATOR);

        // Health factor should improve
        assert(endingUserHealthFactor > startingUserHealthFactor);
        // Liquidator should get collateral
        assert(endingLiquidatorBalance > startingLiquidatorBalance);
        vm.stopPrank();
    }



}

