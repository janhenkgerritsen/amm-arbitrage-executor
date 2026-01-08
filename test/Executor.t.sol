// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {Executor, StepType} from "../src/Executor.sol";
import {ExecutorOwnable} from "../src/ExecutorOwnable.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

// Special marker to simulate a step revert in tests
uint256 constant REVERT_MAGIC = type(uint256).max;

contract TestExecutor is Executor {
    MockERC20 public profitToken;

    constructor(MockERC20 _profitToken) {
        profitToken = _profitToken;
    }

    /// @dev For testing we interpret `data` as
    ///      abi.encode(address pool, address tokenIn, address tokenOut, uint256 profitToMint).
    function executeUniswapV2Step(uint256, address, bytes calldata data) internal override returns (uint256 amountOut) {
        // pool, tokenIn, tokenOut, simulatedProfit
        (,,, uint256 simulatedProfit) = abi.decode(data, (address, address, address, uint256));

        if (simulatedProfit == REVERT_MAGIC) {
            revert("STEP_REVERT");
        }

        profitToken.mint(address(this), simulatedProfit);
        return simulatedProfit;
    }

    /// @dev For testing we interpret `data` as
    ///      abi.encode(address pool, address tokenIn, address tokenOut, uint256 amountToBurn).
    function executeUniswapV3Step(uint256, address, bytes calldata data) internal override returns (uint256 amountOut) {
        (,,, uint256 amountToBurn) = abi.decode(data, (address, address, address, uint256));

        profitToken.burn(address(this), amountToBurn);
        return amountToBurn;
    }
}

contract ExecutorTest is Test {
    TestExecutor internal executor;
    MockERC20 internal profitToken;

    // Dummy pool + route tokens for unit tests
    address internal constant POOL = address(0x111111);
    address internal constant TOKEN_B = address(0x222222);
    address internal constant TOKEN_C = address(0x333333);

    function setUp() public {
        profitToken = new MockERC20("ProfitToken", "PFT", 18);
        executor = new TestExecutor(profitToken);
    }

    function testExecuteRouteSuccess() public {
        uint256 amountIn = 1 ether;
        uint256 expectedProfit = 1 ether;

        // First step tokenIn is profitToken, so we must hold at least amountIn
        profitToken.mint(address(executor), amountIn);

        Executor.Step[] memory steps = new Executor.Step[](1);

        // data = abi.encode(pool, tokenIn, tokenOut, payload)
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V2,
            data: abi.encode(POOL, address(profitToken), address(profitToken), expectedProfit)
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        uint256 profit = executor.executeRoute(route);

        assertEq(profit, expectedProfit, "profit mismatch");
        assertEq(profitToken.balanceOf(address(executor)), amountIn + expectedProfit, "executor did not receive profit");
    }

    function testExecuteMultiStepRouteSuccess() public {
        uint256 amountIn = 2 ether;

        profitToken.mint(address(executor), amountIn);

        // Three V2 steps that each mint some profit
        uint256 p1 = 0.3 ether;
        uint256 p2 = 0.4 ether;
        uint256 p3 = 0.5 ether;
        uint256 totalExpectedProfit = p1 + p2 + p3;

        Executor.Step[] memory steps = new Executor.Step[](3);

        // Token flow: profitToken -> TOKEN_B -> TOKEN_C -> profitToken
        steps[0] =
            Executor.Step({stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, address(profitToken), TOKEN_B, p1)});

        steps[1] = Executor.Step({stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, TOKEN_B, TOKEN_C, p2)});

        steps[2] =
            Executor.Step({stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, TOKEN_C, address(profitToken), p3)});

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        uint256 profit = executor.executeRoute(route);

        assertEq(profit, totalExpectedProfit, "multi-step profit mismatch");
        assertEq(
            profitToken.balanceOf(address(executor)), amountIn + totalExpectedProfit, "executor final balance mismatch"
        );
    }

    function testExecuteRouteOnlyOwner() public {
        uint256 amountIn = 1 ether;

        // Fund executor with enough profitToken so InsufficientInputBalance
        // is not what causes the revert.
        profitToken.mint(address(executor), amountIn);

        // Single dummy step: data = abi.encode(pool, tokenIn, tokenOut)
        Executor.Step[] memory steps = new Executor.Step[](1);
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(address(0x1), address(profitToken), address(profitToken))
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        address attacker = address(0xDEAD);

        vm.prank(attacker);
        vm.expectRevert(ExecutorOwnable.NotOwner.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsWhenFirstStepTokenInDiffersFromProfitToken() public {
        uint256 amountIn = 1 ether;

        // Owner is this test contract
        profitToken.mint(address(executor), amountIn);

        // First step: tokenIn != profitToken
        address wrongStartToken = address(0xBEEF);

        Executor.Step[] memory steps = new Executor.Step[](1);
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(address(0x1), wrongStartToken, address(profitToken))
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.InvalidRouteStartToken.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsWhenLastStepTokenOutDiffersFromProfitToken() public {
        uint256 amountIn = 1 ether;

        profitToken.mint(address(executor), amountIn);

        address intermediateToken = address(0xCAFE);
        address wrongEndToken = address(0xBADD);

        Executor.Step[] memory steps = new Executor.Step[](2);

        // Step 0: profitToken -> intermediateToken
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(address(0x1), address(profitToken), intermediateToken)
        });

        // Step 1: intermediateToken -> wrongEndToken (not profitToken)
        steps[1] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(address(0x2), intermediateToken, wrongEndToken)
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.InvalidRouteEndToken.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsIfInsufficientInputBalance() public {
        uint256 amountIn = 2 ether;

        // Mint less than the required amountIn of the first step's tokenIn (profitToken)
        profitToken.mint(address(executor), 1 ether);

        Executor.Step[] memory steps = new Executor.Step[](1);
        // Single step, tokenIn = profitToken
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V3,
            data: abi.encode(POOL, address(profitToken), address(profitToken), uint256(1 ether))
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.InsufficientInputBalance.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsIfProfitIsZero() public {
        uint256 amountIn = 1 ether;
        uint256 expectedProfit = 0;

        profitToken.mint(address(executor), amountIn);

        // Single V3 step: burns 0, so balanceAfter == balanceBefore => NoProfit
        Executor.Step[] memory steps = new Executor.Step[](1);
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V3,
            data: abi.encode(POOL, address(profitToken), address(profitToken), expectedProfit)
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.NoProfit.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsIfThereIsALoss() public {
        uint256 amountIn = 2 ether;
        uint256 expectedLoss = 1 ether;

        profitToken.mint(address(executor), amountIn);

        // Single V3 step: burns expectedLoss of profitToken -> negative PnL => NoProfit
        Executor.Step[] memory steps = new Executor.Step[](1);
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V3,
            data: abi.encode(POOL, address(profitToken), address(profitToken), expectedLoss)
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.NoProfit.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsOnEmptyRoute() public {
        Executor.Step[] memory steps;

        Executor.Route memory route =
            Executor.Route({amountIn: 1 ether, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.EmptyRoute.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsOnUnknownStepType() public {
        uint256 amountIn = 1 ether;

        profitToken.mint(address(executor), amountIn);

        Executor.Step[] memory steps = new Executor.Step[](1);

        steps[0] = Executor.Step({
            stepType: 255, // unknown
            data: abi.encode(POOL, address(profitToken), address(profitToken), uint256(0))
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(Executor.InvalidStepType.selector);
        executor.executeRoute(route);
    }

    function testExecuteRouteRevertsWhenIntermediateStepReverts() public {
        uint256 amountIn = 1 ether;

        profitToken.mint(address(executor), amountIn);

        // Token flow: profitToken -> TOKEN_B -> TOKEN_C -> profitToken
        // Second step is configured to revert; third step is never reached.
        Executor.Step[] memory steps = new Executor.Step[](3);

        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, address(profitToken), TOKEN_B, uint256(0.1 ether))
        });

        steps[1] =
            Executor.Step({stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, TOKEN_B, TOKEN_C, REVERT_MAGIC)});

        steps[2] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, TOKEN_C, address(profitToken), uint256(0.2 ether))
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(bytes("STEP_REVERT"));
        executor.executeRoute(route);
    }

    /// @dev Invalid token flow between steps should revert
    ///      with InvalidRouteTokenFlow before any step executes.
    function testExecuteRouteRevertsOnInvalidTokenFlow() public {
        uint256 amountIn = 1 ether;

        profitToken.mint(address(executor), amountIn);

        Executor.Step[] memory steps = new Executor.Step[](2);

        // Step 0: profitToken -> TOKEN_B
        steps[0] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, address(profitToken), TOKEN_B, uint256(0.1 ether))
        });

        // Step 1: TOKEN_C -> profitToken (tokenIn mismatches previous tokenOut=TOKEN_B)
        steps[1] = Executor.Step({
            stepType: StepType.UNISWAP_V2, data: abi.encode(POOL, TOKEN_C, address(profitToken), uint256(0.2 ether))
        });

        Executor.Route memory route =
            Executor.Route({amountIn: amountIn, profitToken: address(profitToken), steps: steps});

        vm.expectRevert(
            abi.encodeWithSelector(
                Executor.InvalidRouteTokenFlow.selector,
                TOKEN_B, // expectedTokenIn
                TOKEN_C // actualTokenIn
            )
        );

        executor.executeRoute(route);
    }
}
