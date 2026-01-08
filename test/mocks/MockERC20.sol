// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockERC20 is IERC20 {
    string public name;
    string public symbol;
    uint8 public decimals;

    uint256 public totalSupply;

    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;

    constructor(string memory _name, string memory _symbol, uint8 _decimals) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
    }

    function balanceOf(address account) external view override returns (uint256) {
        return _balances[account];
    }

    function transfer(address to, uint256 amount) external virtual override returns (bool) {
        uint256 fromBal = _balances[msg.sender];
        require(fromBal >= amount, "MockERC20: insufficient balance");
        unchecked {
            _balances[msg.sender] = fromBal - amount;
            _balances[to] += amount;
        }
        return true;
    }

    function allowance(address owner, address spender) external view override returns (uint256) {
        return _allowances[owner][spender];
    }

    function approve(address spender, uint256 amount) external override returns (bool) {
        _allowances[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        uint256 fromBal = _balances[from];
        require(fromBal >= amount, "MockERC20: insufficient balance");
        uint256 curAllowance = _allowances[from][msg.sender];
        require(curAllowance >= amount, "MockERC20: insufficient allowance");

        unchecked {
            _balances[from] = fromBal - amount;
            _balances[to] += amount;
            _allowances[from][msg.sender] = curAllowance - amount;
        }
        return true;
    }

    // --- test-only mint and burn ---
    function mint(address to, uint256 amount) external {
        _balances[to] += amount;
        totalSupply += amount;
    }

    function burn(address from, uint256 amount) external {
        require(_balances[from] >= amount, "MockERC20: insufficient balance for burn");
        _balances[from] -= amount;
        totalSupply -= amount;
    }
}

contract MockERC20BadTransfer is MockERC20 {
    constructor() MockERC20("Bad transfer", "BAD", 18) {}

    function transfer(address, uint256) external pure override returns (bool) {
        return false;
    }
}
