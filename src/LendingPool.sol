// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20LikeMinimal {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

interface IPriceOracle {
    function getPrice(address token) external view returns (uint256);
}

contract LendingPool {
    struct Position {
        uint256 deposited;
        uint256 borrowed;
        uint256 lastAccrued;
    }

    uint256 public constant MAX_LTV_BPS = 7_500;
    uint256 public constant BPS = 10_000;
    uint256 public constant LIQUIDATION_BONUS_BPS = 10_500;
    uint256 public constant SECONDS_PER_YEAR = 365 days;

    address public immutable collateralToken;
    address public immutable debtToken;
    IPriceOracle public immutable oracle;
    uint256 public immutable annualInterestBps;

    mapping(address => Position) public positions;

    event Deposited(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Liquidated(address indexed liquidator, address indexed user, uint256 repaidAmount, uint256 seizedCollateral);

    constructor(address _collateralToken, address _debtToken, address _oracle, uint256 _annualInterestBps) {
        require(_collateralToken != address(0), "LendingPool: zero collateral token");
        require(_debtToken != address(0), "LendingPool: zero debt token");
        require(_oracle != address(0), "LendingPool: zero oracle");

        collateralToken = _collateralToken;
        debtToken = _debtToken;
        oracle = IPriceOracle(_oracle);
        annualInterestBps = _annualInterestBps;
    }

    function deposit(uint256 amount) external {
        require(amount > 0, "LendingPool: zero deposit");
        _accrueInterest(msg.sender);

        positions[msg.sender].deposited += amount;
        _safeTransferFrom(collateralToken, msg.sender, address(this), amount);

        emit Deposited(msg.sender, amount);
    }

    function borrow(uint256 amount) external {
        require(amount > 0, "LendingPool: zero borrow");
        _accrueInterest(msg.sender);

        Position storage position = positions[msg.sender];
        require(position.deposited > 0, "LendingPool: no collateral");

        uint256 maxBorrowValue = _maxBorrowValue(position.deposited);
        uint256 nextBorrowValue = _debtValue(position.borrowed + amount);
        require(nextBorrowValue <= maxBorrowValue, "LendingPool: exceeds max LTV");
        require(IERC20LikeMinimal(debtToken).balanceOf(address(this)) >= amount, "LendingPool: insufficient pool liquidity");

        position.borrowed += amount;
        _safeTransfer(debtToken, msg.sender, amount);

        emit Borrowed(msg.sender, amount);
    }

    function repay(uint256 amount) external returns (uint256 repaidAmount) {
        require(amount > 0, "LendingPool: zero repay");
        _accrueInterest(msg.sender);

        Position storage position = positions[msg.sender];
        require(position.borrowed > 0, "LendingPool: no debt");

        repaidAmount = amount > position.borrowed ? position.borrowed : amount;
        position.borrowed -= repaidAmount;
        _safeTransferFrom(debtToken, msg.sender, address(this), repaidAmount);

        emit Repaid(msg.sender, repaidAmount);
    }

    function withdraw(uint256 amount) external {
        require(amount > 0, "LendingPool: zero withdraw");
        _accrueInterest(msg.sender);

        Position storage position = positions[msg.sender];
        require(position.deposited >= amount, "LendingPool: insufficient collateral");

        position.deposited -= amount;
        require(position.borrowed == 0 || healthFactor(msg.sender) > 1e18, "LendingPool: unhealthy position");

        _safeTransfer(collateralToken, msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    function liquidate(address user, uint256 repayAmount) external returns (uint256 seizedCollateral) {
        require(repayAmount > 0, "LendingPool: zero liquidation");
        _accrueInterest(user);
        require(healthFactor(user) < 1e18, "LendingPool: position healthy");

        Position storage position = positions[user];
        uint256 actualRepay = repayAmount > position.borrowed ? position.borrowed : repayAmount;
        require(actualRepay > 0, "LendingPool: no debt");

        uint256 collateralPrice = oracle.getPrice(collateralToken);
        uint256 debtPrice = oracle.getPrice(debtToken);

        seizedCollateral =
            (((actualRepay * debtPrice) * LIQUIDATION_BONUS_BPS) / BPS) / collateralPrice;
        require(seizedCollateral > 0, "LendingPool: zero seize");
        if (seizedCollateral > position.deposited) {
            seizedCollateral = position.deposited;
        }

        position.borrowed -= actualRepay;
        position.deposited -= seizedCollateral;

        _safeTransferFrom(debtToken, msg.sender, address(this), actualRepay);
        _safeTransfer(collateralToken, msg.sender, seizedCollateral);

        emit Liquidated(msg.sender, user, actualRepay, seizedCollateral);
    }

    function healthFactor(address user) public view returns (uint256) {
        Position memory position = _previewPosition(user);
        if (position.borrowed == 0) {
            return type(uint256).max;
        }

        uint256 maxBorrowValue = _maxBorrowValue(position.deposited);
        uint256 debtValue = _debtValue(position.borrowed);
        return (maxBorrowValue * 1e18) / debtValue;
    }

    function getUserPosition(address user)
        external
        view
        returns (uint256 deposited, uint256 borrowed, uint256 currentHealthFactor)
    {
        Position memory position = _previewPosition(user);
        return (position.deposited, position.borrowed, healthFactor(user));
    }

    function previewDebt(address user) external view returns (uint256) {
        return _previewPosition(user).borrowed;
    }

    function _previewPosition(address user) internal view returns (Position memory position) {
        position = positions[user];

        if (position.borrowed == 0 || position.lastAccrued == 0 || block.timestamp <= position.lastAccrued) {
            return position;
        }

        uint256 elapsed = block.timestamp - position.lastAccrued;
        uint256 interest = (position.borrowed * annualInterestBps * elapsed) / (BPS * SECONDS_PER_YEAR);
        position.borrowed += interest;
        position.lastAccrued = block.timestamp;
    }

    function _accrueInterest(address user) internal {
        Position storage position = positions[user];

        if (position.lastAccrued == 0) {
            position.lastAccrued = block.timestamp;
            return;
        }

        if (position.borrowed == 0 || block.timestamp <= position.lastAccrued) {
            position.lastAccrued = block.timestamp;
            return;
        }

        uint256 elapsed = block.timestamp - position.lastAccrued;
        uint256 interest = (position.borrowed * annualInterestBps * elapsed) / (BPS * SECONDS_PER_YEAR);
        position.borrowed += interest;
        position.lastAccrued = block.timestamp;
    }

    function _maxBorrowValue(uint256 collateralAmount) internal view returns (uint256) {
        uint256 collateralPrice = oracle.getPrice(collateralToken);
        uint256 collateralValue = (collateralAmount * collateralPrice) / 1e18;
        return (collateralValue * MAX_LTV_BPS) / BPS;
    }

    function _debtValue(uint256 debtAmount) internal view returns (uint256) {
        uint256 debtPrice = oracle.getPrice(debtToken);
        return (debtAmount * debtPrice) / 1e18;
    }

    function _safeTransfer(address token, address to, uint256 amount) internal {
        (bool success, bytes memory data) =
            token.call(abi.encodeWithSelector(IERC20LikeMinimal.transfer.selector, to, amount));
        require(success && (data.length == 0 || abi.decode(data, (bool))), "LendingPool: transfer failed");
    }

    function _safeTransferFrom(address token, address from, address to, uint256 amount) internal {
        (bool success, bytes memory data) =
            token.call(abi.encodeWithSelector(IERC20LikeMinimal.transferFrom.selector, from, to, amount));
        require(success && (data.length == 0 || abi.decode(data, (bool))), "LendingPool: transferFrom failed");
    }
}
