// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {Executor} from "../../src/Executor.sol";
import {UniswapV3Executor} from "../../src/libraries/UniswapV3Executor.sol";
import {PangolinV3Executor} from "../../src/libraries/PangolinV3Executor.sol";
import {StepType} from "../../src/libraries/StepType.sol";
import {IUniswapV3Pool} from "../../src/interfaces/IUniswapV3Pool.sol";
import {IPangolinV3Pool} from "../../src/interfaces/IPangolinV3Pool.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract ExecutorMultiHopForkTest is Test {
    uint256 internal fork;

    // Avalanche C-Chain addresses
    address constant WAVAX = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7;
    address constant WETH = 0x49D5c2BdFfac6CE2BFdB6640F4F80f226bc10bAB;
    address constant USDC = 0xB97EF9Ef8734C71904D8002F8b6Bc66Dd9c48a6E;

    // Uniswap V3 WETH/WAVAX pool
    address constant UNISWAP_V3_POOL = 0x7b602f98D71715916E7c963f51bfEbC754aDE2d0;

    // Pangolin V3 WETH/WAVAX pool
    address constant PANGOLIN_V3_POOL = 0x840C5f0167e3A335BE0938916962C38C16B948df;

    // Blackhole V2 WAVAX/USDC pool
    address constant BLACKHOLE_V2_PAIR = 0x737F1cab9CD97c40BBe4D59c85b0d2C1fdBaA37D;

    // Blackhole V3 WETH/USDC pool
    address constant BLACKHOLE_V3_PAIR = 0xF6b5Fc4F5999ffbDDBc1c2f4b0de790fBf5344Ea;

    // Pharaoh V3 USDC/WAVAX pool
    address constant PHARAOH_V3_PAIR = 0xa20c959b19F114e9C2D81547734CdC1110bd773D;

    Executor internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("AVALANCHE_RPC_URL"));

        executor = new Executor();

        // Fund the executor with WAVAX as input for the route
        uint256 amountIn = 1e18; // 1 WAVAX
        deal(WAVAX, address(executor), amountIn);

        // Sanity checks on pools so we don't silently test the wrong pair
        _assertUniswapV3PoolTokens();
        _assertPangolinV3PoolTokens();
    }

    function _assertUniswapV3PoolTokens() internal view {
        IUniswapV3Pool pool = IUniswapV3Pool(UNISWAP_V3_POOL);
        address t0 = pool.token0();
        address t1 = pool.token1();

        bool ok = (t0 == WETH && t1 == WAVAX) || (t0 == WAVAX && t1 == WETH);
        require(ok, "unexpected Uniswap V3 pool tokens");
    }

    function _assertPangolinV3PoolTokens() internal view {
        IPangolinV3Pool pool = IPangolinV3Pool(PANGOLIN_V3_POOL);
        address t0 = pool.token0();
        address t1 = pool.token1();

        bool ok = (t0 == WETH && t1 == WAVAX) || (t0 == WAVAX && t1 == WETH);
        require(ok, "unexpected Pangolin V3 pool tokens");
    }

    /// @notice Multi-hop route:
    ///  1) WAVAX -> WETH on Uniswap V3
    ///  2) WETH  -> WAVAX on Pangolin V3
    ///
    /// Because of fees this will not be profitable in practice, so we expect
    /// the executor to eventually revert with NoProfit, but this does test:
    ///  - multi-hop execution
    ///  - the correct executors are used
    ///  - v3 callbacks go through the Executor
    ///  - PnL check works on a fork with real pools
    function testFork_Executor_MultiHop_WAVAX_UniswapV3_PangolinV3_NoProfit() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        // Double-check that executor has enough WAVAX for the first step
        IERC20 wavax = IERC20(WAVAX);
        assertEq(wavax.balanceOf(address(executor)), amountIn, "executor WAVAX balance must equal amountIn");

        // Build steps:
        // Step 1: Uniswap V3 WAVAX -> WETH
        // Step 2: Pangolin V3 WETH -> WAVAX
        Executor.Step[] memory steps = new Executor.Step[](2);

        // data = abi.encode(pool, tokenIn, tokenOut)
        steps[0] = Executor.Step({stepType: StepType.UNISWAP_V3, data: abi.encode(UNISWAP_V3_POOL, WAVAX, WETH)});
        steps[1] = Executor.Step({stepType: StepType.PANGOLIN_V3, data: abi.encode(PANGOLIN_V3_POOL, WETH, WAVAX)});

        Executor.Route memory route = Executor.Route({amountIn: amountIn, profitToken: WAVAX, steps: steps});

        // Because of fees, WAVAX after the round-trip will almost certainly be
        // less than or equal to the starting balance, so we expect the PnL check
        // in the Executor to fail with NoProfit.
        vm.expectRevert(Executor.NoProfit.selector);
        executor.executeRoute(route);
    }

    /// @notice Multi-hop route where the second step is intentionally invalid.
    ///  1) valid Uniswap V3 swap WAVAX -> WETH
    ///  2) invalid Uniswap V3 swap WETH -> bogusToken (not a pool token)
    ///
    /// We expect the second step to revert with UniswapV3Executor.InvalidTokens.
    function testFork_Executor_MultiHop_RevertOnInvalidSecondStep() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        IERC20 wavax = IERC20(WAVAX);
        assertEq(wavax.balanceOf(address(executor)), amountIn, "executor WAVAX balance must equal amountIn");

        // Step 1: valid Uniswap V3 swap WAVAX -> WETH
        // Step 2: invalid Uniswap V3 swap WETH -> bogusToken
        address bogusToken = address(0xDEAD);

        Executor.Step[] memory steps = new Executor.Step[](3);

        // data = abi.encode(pool, tokenIn, tokenOut)
        steps[0] = Executor.Step({stepType: StepType.UNISWAP_V3, data: abi.encode(UNISWAP_V3_POOL, WAVAX, WETH)});
        steps[1] = Executor.Step({stepType: StepType.UNISWAP_V3, data: abi.encode(UNISWAP_V3_POOL, WETH, bogusToken)});

        // Dummy third step to satisfy final tokenOut = profitToken check
        steps[2] = Executor.Step({stepType: StepType.UNISWAP_V3, data: abi.encode(UNISWAP_V3_POOL, WETH, WAVAX)});

        Executor.Route memory route = Executor.Route({amountIn: amountIn, profitToken: WAVAX, steps: steps});

        // Second step has to fail in UniswapV3Executor with InvalidTokens error
        vm.expectRevert(UniswapV3Executor.InvalidTokens.selector);
        executor.executeRoute(route);
    }

    /// @notice 3-hop route:
    ///  1) WAVAX -> WETH via Uniswap V3
    ///  2) WETH  -> USDC via Pharaoh V3
    ///  3) USDC  -> WAVAX via Blackhole V2
    ///
    /// The start and end token are WAVAX, but we expect NO profit,
    /// so the Executor should revert with NoProfit.
    function testFork_Executor_ThreeHop_WAVAX_WETH_USDC_WAVAX() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        IERC20 wavax = IERC20(WAVAX);
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));
        assertEq(execWavaxBefore, amountIn, "executor WAVAX balance must equal amountIn");

        // 3 steps:
        //  1) WAVAX -> WETH  (Blackhole V2)
        //  2) WETH  -> USDC  (Blackhole V3)
        //  3) USDC  -> WAVAX (Pharaoh V3)
        Executor.Step[] memory steps = new Executor.Step[](3);

        // data = abi.encode(poolOrPair, tokenIn, tokenOut)
        steps[0] = Executor.Step({stepType: StepType.BLACKHOLE_V2, data: abi.encode(BLACKHOLE_V2_PAIR, WAVAX, WETH)});
        steps[1] = Executor.Step({stepType: StepType.BLACKHOLE_V3, data: abi.encode(BLACKHOLE_V3_PAIR, WETH, USDC)});
        steps[2] = Executor.Step({stepType: StepType.PHARAOH_V3, data: abi.encode(PHARAOH_V3_PAIR, USDC, WAVAX)});

        Executor.Route memory route = Executor.Route({amountIn: amountIn, profitToken: WAVAX, steps: steps});

        // On an arbitrary block state this 3-hop is almost certainly not profitable,
        // so we expect a NoProfit revert.
        vm.expectRevert(Executor.NoProfit.selector);
        executor.executeRoute(route);
    }

    /// @notice Multi-hop route where the second step is invalid because it has the tokens in the wrong order.
    ///  1) valid Uniswap V3 swap WAVAX -> WETH
    ///  2) invalid Pangolin V3 swap WAVAX -> WETH (should be the other way around)
    ///
    /// We expect the second step to revert with Executor.InvalidRouteTokenFlow.
    function testFork_Executor_MultiHop_RevertOnWrongTokenOrderInSecondStep() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        IERC20 wavax = IERC20(WAVAX);
        assertEq(wavax.balanceOf(address(executor)), amountIn, "executor WAVAX balance must equal amountIn");

        // Step 1: valid Uniswap V3 swap WAVAX -> WETH
        // Step 2: Invalid Pangolin V3 WAVAX -> WETH (wrong order)

        Executor.Step[] memory steps = new Executor.Step[](3);

        // data = abi.encode(pool, tokenIn, tokenOut)
        steps[0] = Executor.Step({stepType: StepType.UNISWAP_V3, data: abi.encode(UNISWAP_V3_POOL, WAVAX, WETH)});
        steps[1] = Executor.Step({stepType: StepType.PANGOLIN_V3, data: abi.encode(PANGOLIN_V3_POOL, WAVAX, WETH)});

        // Dummy third step to satisfy final tokenOut = profitToken check
        steps[2] = Executor.Step({stepType: StepType.UNISWAP_V3, data: abi.encode(UNISWAP_V3_POOL, WETH, WAVAX)});

        Executor.Route memory route = Executor.Route({amountIn: amountIn, profitToken: WAVAX, steps: steps});

        // Second step has to fail in Executor with InvalidRouteTokenFlow error
        vm.expectRevert(Executor.InvalidRouteTokenFlow.selector);
        executor.executeRoute(route);
    }
}
