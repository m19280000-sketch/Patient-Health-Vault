# Patient Health Vault

A secure, patient-controlled health record system built on blockchain technology with selective sharing capabilities for healthcare providers and emergency access for first responders.

## Overview

The Patient Health Vault is a decentralized health information system that puts patients in complete control of their medical data. Built using Clarity smart contracts on the Stacks blockchain, this system ensures data privacy, security, and selective access while maintaining interoperability with healthcare providers.

## Key Features

### 🔒 **Patient-Controlled Data Ownership**
- Patients have complete ownership and control over their health records
- Cryptographically secure storage with patient-managed access keys
- Immutable audit trails for all data access and modifications

### 🏥 **Selective Healthcare Provider Access**
- Granular permission system for healthcare providers
- Time-bound and scope-limited access grants
- Revocable permissions with immediate effect

### 🚑 **Emergency Access Protocol**
- Critical medical information accessible to verified first responders
- Emergency override with proper audit trails
- Life-saving data availability during critical situations

## Smart Contract Architecture

### 1. Health Record Storage Contract
**Purpose**: Securely store encrypted health records with patient ownership controls.

**Key Functions**:
- Store encrypted health records linked to patient wallets
- Update medical information with proper verification
- Maintain data integrity and version control
- Provide secure retrieval mechanisms

### 2. Access Permission Contract
**Purpose**: Manage healthcare provider access permissions and authorization levels.

**Key Functions**:
- Grant time-bound access to specific providers
- Define scope and level of access (read-only, specific records, etc.)
- Revoke permissions instantly
- Audit all permission changes

### 3. Emergency Access Contract  
**Purpose**: Provide emergency medical information to verified first responders.

**Key Functions**:
- Store critical emergency medical information
- Verify first responder credentials
- Log all emergency access events
- Provide quick access to life-saving information

## Technical Specifications

- **Blockchain**: Stacks (Bitcoin Layer 2)
- **Smart Contract Language**: Clarity
- **Data Storage**: Encrypted on-chain with off-chain backups
- **Access Control**: Multi-signature and time-lock mechanisms
- **Interoperability**: HL7 FHIR compatible data formats

## Security Features

- **End-to-End Encryption**: All health data encrypted before blockchain storage
- **Zero-Knowledge Proofs**: Verify access without exposing sensitive data  
- **Multi-Factor Authentication**: Required for all access modifications
- **Immutable Audit Logs**: Complete transaction history on blockchain
- **HIPAA Compliance**: Designed to meet healthcare privacy regulations

## Use Cases

### For Patients
- Maintain complete control over personal health records
- Grant temporary access to new healthcare providers
- Ensure emergency medical information is available when needed
- Track who accessed their data and when

### For Healthcare Providers  
- Access authorized patient records securely
- Update patient information with proper permissions
- Collaborate with other providers through controlled data sharing
- Maintain compliance with privacy regulations

### For Emergency Responders
- Quickly access critical medical information during emergencies
- Understand patient allergies, medications, and conditions
- Make informed decisions with complete medical context
- Document emergency access for audit purposes

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Stacks Wallet](https://wallet.hiro.so/) for blockchain interactions
- Node.js for running tests and utilities

### Installation

```bash
# Clone the repository
git clone https://github.com/m19280000-sketch/Patient-Health-Vault.git

# Navigate to project directory
cd Patient-Health-Vault

# Install dependencies
npm install

# Run contract checks
clarinet check

# Run tests
clarinet test
```

## Development

### Project Structure
```
Patient-Health-Vault/
├── contracts/
│   ├── health-record-storage.clar
│   ├── access-permission.clar
│   └── emergency-access.clar
├── tests/
│   ├── health-record-storage_test.ts
│   ├── access-permission_test.ts
│   └── emergency-access_test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
└── Clarinet.toml
```

### Testing
Run the test suite to ensure all contracts function correctly:
```bash
clarinet test
```

### Deployment
Deploy to testnet for testing:
```bash
clarinet deploy --testnet
```

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add some amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## Privacy & Compliance

This system is designed with privacy-by-design principles and aims to comply with:
- HIPAA (Health Insurance Portability and Accountability Act)
- GDPR (General Data Protection Regulation) 
- State-level healthcare privacy laws
- Blockchain-specific regulations

## Roadmap

- [ ] Core smart contract implementation
- [ ] Web3 frontend application
- [ ] Mobile application for patients
- [ ] Healthcare provider integration APIs
- [ ] Emergency responder dashboard
- [ ] Multi-chain deployment
- [ ] Advanced privacy features

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Support

For questions, issues, or contributions:
- Create an issue on GitHub
- Contact: m19280000-sketch@users.noreply.github.com
- Documentation: [Project Wiki](https://github.com/m19280000-sketch/Patient-Health-Vault/wiki)

---

**⚠️ Important Notice**: This system handles sensitive health information. Always follow best practices for security, encryption, and compliance with relevant healthcare regulations in your jurisdiction.