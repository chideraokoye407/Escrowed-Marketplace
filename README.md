# 🛒 Escrowed Marketplace

A decentralized marketplace smart contract built on Stacks blockchain that provides secure transactions through escrow functionality. Funds are held in escrow until the buyer confirms delivery, ensuring trust between buyers and sellers.

## 🌟 Features

- 📝 **Create Listings**: Sellers can create product listings with title, description, and price
- 💰 **Secure Purchases**: Buyers' funds are held in escrow during transactions
- ✅ **Delivery Confirmation**: Buyers confirm delivery to release funds to sellers
- ❌ **Purchase Cancellation**: Buyers can cancel and get refunds before delivery
- ⚖️ **Dispute Resolution**: Contract owner can resolve disputes between parties
- 🗑️ **Listing Management**: Sellers can remove their active listings

## 🚀 Getting Started

### Prerequisites

- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
git clone <repository-url>
cd escrowed-marketplace
clarinet check
```

## 📖 Usage

### For Sellers

#### Create a Listing
```clarity
(contract-call? .escrowed-marketplace create-listing "iPhone 13" "Brand new iPhone 13 Pro Max" u1000000)
```

#### Remove a Listing
```clarity
(contract-call? .escrowed-marketplace remove-listing u1)
```

### For Buyers

#### Purchase an Item
```clarity
(contract-call? .escrowed-marketplace purchase-item u1)
```

#### Confirm Delivery
```clarity
(contract-call? .escrowed-marketplace confirm-delivery u1)
```

#### Cancel Purchase
```clarity
(contract-call? .escrowed-marketplace cancel-purchase u1)
```

### Read-Only Functions

#### Get Listing Details
```clarity
(contract-call? .escrowed-marketplace get-listing u1)
```

#### Check Escrow Information
```clarity
(contract-call? .escrowed-marketplace get-escrow-info u1)
```

#### Get Contract Balance
```clarity
(contract-call? .escrowed-marketplace get-contract-balance)
```

## 🔄 Transaction Flow

1. **📋 Listing Creation**: Seller creates a listing with product details and price
2. **🛍️ Purchase**: Buyer purchases item, funds are transferred to escrow
3. **📦 Delivery**: Seller ships the product to buyer
4. **✅ Confirmation**: Buyer confirms delivery, funds are released to seller
5. **🎉 Completion**: Transaction is marked as completed

## 🛡️ Security Features

- **Escrow Protection**: Funds are held securely until delivery confirmation
- **Authorization Checks**: Only authorized users can perform specific actions
- **Dispute Resolution**: Contract owner can intervene in case of disputes
- **Status Validation**: Prevents invalid state transitions

## 📊 Contract States

- **active**: Listing is available for purchase
- **purchased**: Item has been bought, funds in escrow
- **completed**: Delivery confirmed, funds released
- **refunded**: Purchase cancelled, funds returned
- **removed**: Listing removed by seller

## 🧪 Testing

```bash
clarinet test
```

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

This project is licensed under the MIT License.
```

**Git Commit Message:**
```
feat: implement escrowed marketplace MVP with secure multi-step transactions
```

**GitHub Pull Request Title:**
```
🛒 Add Escrowed Marketplace Smart Contract MVP
```

**GitHub Pull Request Description:**
```
## Summary
Added a complete escrowed marketplace smart contract that enables secure peer-to-peer transactions through escrow functionality.

## Features Added
- ✅ Listing creation and management
- ✅ Secure purchase with escrow protection  
- ✅ Delivery confirmation system
- ✅ Purchase cancellation with refunds
- ✅ Dispute resolution mechanism
- ✅ Comprehensive read-only functions

## Technical Details
- Multi-step transaction flow with state management
- STX token escrow functionality
- Authorization and validation checks
- Clean error handling with descriptive error codes

## Files Added
- `contracts/escrowed-marketplace.clar` - Main smart contract
- `README.md` - Documentation and usage instructions

This MVP demonstrates secure multi-step transactions and provides a foundation for a decentralized marketplace platform.

