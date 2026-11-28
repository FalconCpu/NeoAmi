# USB Host Implementation - Minimum Viable Software

## Overview
This document describes the minimum USB host software implementation that has been created to test your USB hardware controller. The implementation focuses on sending USB packets and observing device responses via a logic analyzer.

## Current State

### Hardware Assumptions
- TX FIFO: Can transmit bytes with bit stuffing enabled (automatically handles bit stuffing on the hardware side)
- EOP (End of Packet): Triggered by TX FIFO running dry
- RX Interface: Can read incoming bytes via `hwregs.usb_rx` (returns -1 when no data available)
- CRC: Implemented in software (not in hardware)

### Software Architecture

The implementation is split across two main files:

#### 1. `usb.fpl` - Core USB Protocol Functions

**Constants Defined:**
- `USB_SYNC` (0x80): SYNC byte for packet synchronization
- PID types: TOKEN_OUT, TOKEN_IN, TOKEN_SETUP, DATA0, DATA1, ACK, NAK, SOF
- Request types: GET_DESCRIPTOR, DESC_DEVICE

**Core Functions:**

- **`usb_wait_fifo_space()`**: Polls TX FIFO until space is available
- **`usb_send_byte(byte: Int)`**: Sends a single byte with FIFO space checking
- **`usb_send_packet_header(pid: Int, addr: Int, endpoint: Int)`**: Sends USB token packet header
  - SYNC byte
  - PID byte
  - Address and endpoint fields
  
- **`usb_send_data_packet(pid: Int, data: Pointer<Char>, length: Int)`**: Sends data packet
  - SYNC byte
  - PID byte
  - Data payload
  - **CRC16**: Automatically calculated and appended (2 bytes, LSB-first)

- **`usb_send_handshake(pid: Int)`**: Sends handshake packets (ACK/NAK)

- **`usb_crc5(addr: Int, endpoint: Int) -> Int`**: Calculates 5-bit CRC for token packets
  - Implements USB CRC5 polynomial (0x05)
  - Used internally by token packet functions

- **`usb_crc16(data: Pointer<Char>, length: Int) -> Int`**: Calculates 16-bit CRC for data packets
  - Implements USB CRC16-CCITT polynomial (0xA001 reflected)
  - Used internally by data packet functions


- **`usb_send_setup_packet(device_addr, endpoint, request_data)`**: Sends SETUP token with 8-byte request
- **`usb_send_in_token(device_addr, endpoint)`**: Sends IN token to request data
- **`usb_send_out_token(device_addr, endpoint, data, length)`**: Sends OUT token with data
- **`usb_send_sof()`**: Sends Start of Frame token

#### 2. `main.fpl` - Test Harness

The main function now includes a USB test sequence that sends:

**Test 1: SOF Tokens (3 packets)**
- Tests basic packet transmission
- SOF tokens trigger device enumeration on some USB devices

**Test 2: IN Token**
- Sends an IN token to device address 0, endpoint 0
- Requests data from the device

**Test 3: SETUP Packet**
- Sends a GET_DESCRIPTOR request for the device descriptor
- Uses standard USB device request structure:
  ```
  bmRequestType: 0x80 (Device-to-Host, Standard, Device)
  bRequest: 0x06 (GET_DESCRIPTOR)
  wValue: 0x0100 (Device descriptor)
  wIndex: 0x0000
  wLength: 0x0040 (64 bytes)
  ```

**Test 4: Response Listening**
- Attempts to read incoming USB responses
- Logs any received bytes

## USB Protocol Packet Structure

### Token Packets (OUT, IN, SETUP, SOF)
```
Byte 0: SYNC (0x80)
Byte 1: PID (Packet ID)
Bytes 2-3: Token data (address, endpoint, or frame number)
```

### Data Packets (DATA0, DATA1)
```
Byte 0: SYNC (0x80)
Byte 1: PID (0xC3 for DATA0, 0x4B for DATA1)
Bytes 2 to N: Payload data
Bytes N+1-N+2: CRC16 (omitted in current implementation)
```

### Handshake Packets (ACK, NAK)
```
Byte 0: SYNC (0x80)
Byte 1: PID (0xD2 for ACK, 0x5A for NAK)
```

## Important Notes

1. **Bit Stuffing**: Currently handled entirely in hardware. Software sends unencoded bytes.

2. **CRC Handling**: 
   - CRC5 for token packets (not implemented - placeholder)
   - CRC16 for data packets (not implemented - placeholder)
   - These will be needed before communicating with real USB devices

3. **Device Enumeration**:
   - Current implementation doesn't perform full enumeration
   - Just sends probe packets that a USB device should respond to
   - Useful for verifying hardware works

4. **Electrical Characteristics**:
   - Assumes differential signaling on D+ and D- lines (handled in hardware)
   - SYNC byte (0x80) provides clock recovery for receiver

## Next Steps for Full Implementation

1. **Add CRC Generation**
   - CRC5 for token packets (11 bits → 5 bits)
   - CRC16 for data packets (payload → 16 bits)

2. **Implement State Machine**
   - Track device state (waiting for response, got ACK, got NAK, timeout)
   - Handle retransmission logic
   - Implement timeout handling

3. **Full Bus Enumeration**
   - Bus reset sequence
   - Device address assignment
   - Configuration descriptor reading
   - Interface and endpoint discovery

4. **Response Handling**
   - Parse incoming tokens
   - Validate packet integrity
   - Log detailed transaction information

## Testing with Logic Analyzer

When running this code with a logic analyzer connected to your USB lines, you should observe:

1. **Clock Recovery**: SYNC bytes providing clock edges
2. **Packet Sequences**: Properly formatted USB packets with correct PID bytes
3. **Device Response**: If a USB device is connected, you should see handshake responses (ACK/NAK)

## Compilation

The code compiles with `fplcomp files.fplprj` and produces the binary in `asm.hex`.

## Hardware Interface

The implementation uses:
- `hwregs.usb_tx`: Write bytes to transmit; read to get free FIFO slots
- `hwregs.usb_rx`: Read incoming bytes (-1 if no data available)
