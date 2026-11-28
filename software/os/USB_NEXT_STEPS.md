# USB Implementation - Next Steps Checklist

## ✅ Completed Tasks

### Core Implementation
- ✅ USB packet header transmission (SYNC + PID + tokens)
- ✅ USB data packet transmission (SYNC + PID + payload)
- ✅ Handshake packet transmission (ACK/NAK)
- ✅ SOF (Start of Frame) packet transmission
- ✅ SETUP packet creation and transmission
- ✅ IN/OUT token transmission

### CRC Implementation (Just Added!)
- ✅ CRC5 calculation for token packets (polynomial 0x05)
- ✅ CRC16 calculation for data packets (polynomial 0xA001)
- ✅ Automatic CRC appending to all packets
- ✅ Bit-by-bit CRC processing (reflects input/output)
- ✅ Correct USB packet structure with CRC

### Testing Infrastructure
- ✅ Test sequence in main() that sends multiple packets
- ✅ SOF token transmission (3 packets)
- ✅ IN token to device address 0, endpoint 0
- ✅ SETUP packet with GET_DESCRIPTOR request
- ✅ Response listening and logging

### Documentation
- ✅ Implementation summary
- ✅ CRC algorithm documentation
- ✅ Quick start guide
- ✅ Before/after comparison
- ✅ Code comments in implementation

### Compilation
- ✅ Code compiles without errors
- ✅ Binary generated: asm.hex (40,680 bytes)
- ✅ No warnings or issues

---

## 📋 Immediate Next Steps (This Session)

### 1. Test with Logic Analyzer
```
Priority: CRITICAL
Time: 15-30 minutes
Steps:
  1. Program FPGA with asm.hex
  2. Connect logic analyzer to D+/D- lines
  3. Run USB test
  4. Observe:
     - SYNC bytes (0x80 encoding)
     - PID bytes (0xE1=OUT, 0x69=IN, 0x2D=SETUP, 0xA5=SOF)
     - CRC5 values in token byte 2
     - CRC16 values at end of data packets
```

**Expected Results:**
- ✅ Clear packet sequences on D+ and D-
- ✅ SYNC edges for clock recovery
- ✅ Valid CRC values in correct positions
- ✅ No corruption or missing bits

### 2. Connect USB Device (Optional but Recommended)
```
Priority: HIGH (if you have test equipment)
Time: 20-30 minutes
Equipment Needed:
  - USB device or USB analyzer tool
  - USB Type-A adapter for your platform
  
Steps:
  1. Identify USB device port on hardware
  2. Connect USB device or analyzer
  3. Run USB test program
  4. Observe:
     - Device recognizes packets
     - Device sends handshake response
     - ACK/NAK bytes visible on logic analyzer
```

**Expected Results:**
- ✅ Device responds within ~500 µs
- ✅ ACK packets (SYNC + 0xD2) visible
- ✅ NAK packets (SYNC + 0x5A) visible
- ✅ No CRC errors reported

### 3. Verify Packet Structure
```
Priority: MEDIUM
Time: 10 minutes
Using logic analyzer saved data:
  1. Export packet data
  2. Manually verify byte sequence:
     [SYNC][PID][ADDR+EP_LO][EP_HI+CRC5]
  3. Calculate expected CRC5 values
  4. Compare with captured data
  5. Verify CRC16 at end of data packets
```

**Tools to Help:**
- Python script to calculate expected CRC values
- USB packet structure reference (included in docs)

---

## 🔧 Short-Term Tasks (Next 1-2 Hours)

### 4. Implement Response Parsing
```
Complexity: Medium
Time: 30-45 minutes
Task:
  - Parse incoming SYNC/PID bytes
  - Identify packet types
  - Validate CRC on received packets
  - Log structured packet information

Code Location: usb.fpl - usb_recv_packet() function
```

**Example Implementation:**
```fpl
fun usb_parse_packet() -> Bool
    # Read SYNC byte
    var sync = usb_read_byte()
    if sync != 0x80
        kprintf("Invalid SYNC: %02x\n", sync)
        return false
    
    # Read PID byte
    var pid = usb_read_byte()
    kprintf("Got packet PID: %02x\n", pid)
    
    # Dispatch based on PID type
    if pid = USB_PID_ACK
        kprintf("Device ACK received\n")
    elif pid = USB_PID_NAK
        kprintf("Device NAK received\n")
    
    return true
```

### 5. Add Packet Validation
```
Complexity: Medium
Time: 20-30 minutes
Task:
  - Validate received CRC5 on token packets
  - Validate received CRC16 on data packets
  - Add error counters
  - Log CRC mismatches

Code Location: usb.fpl - Add new functions
```

### 6. Implement Timeout Handling
```
Complexity: Low
Time: 15 minutes
Task:
  - Add timeout when waiting for device response
  - Log timeouts
  - Continue to next packet

Code Location: usb.fpl - usb_recv_packet() function
```

---

## 📚 Medium-Term Tasks (1-2 Hours - Next Session)

### 7. Implement Bus Reset Sequence
```
Complexity: Medium
Time: 45-60 minutes
Task:
  - Drive D- low for 10+ ms
  - Wait for device to initialize
  - Resume normal operation
  - Log reset events

USB Spec: Section 7.1.7.1
```

### 8. Implement Device Enumeration
```
Complexity: High
Time: 2-3 hours
Task:
  1. Send SOF tokens periodically (1 kHz)
  2. Wait for device attachment
  3. Reset device
  4. Send SETUP packet for GET_DESCRIPTOR
  5. Receive device descriptor (64 bytes)
  6. Store descriptor in memory
  7. Assign device address
  8. Query configuration descriptor

Requires:
  - Packet parsing (from #4)
  - Timeout handling (from #6)
  - Response validation (from #5)
```

### 9. Add Device State Machine
```
Complexity: High
Time: 1-2 hours
Task:
  - Idle state: Wait for device
  - Reset state: Perform bus reset
  - Enumeration state: Send descriptors queries
  - Ready state: Device ready for communication
  - Error state: Handle errors gracefully

Improves:
  - Reliability
  - Debuggability
  - Future feature addition
```

---

## 🎯 Long-Term Goals (End of Project)

### 10. Implement Full USB Protocol Stack
- ✓ Control transfers (SETUP/DATA/STATUS)
- ✓ Bulk transfers
- ✓ Interrupt transfers
- ✓ Isochronous transfers

### 11. Test with Multiple Devices
- USB Mouse
- USB Keyboard
- USB Storage Device
- USB Hub
- USB Printer

### 12. Performance Optimization
- If CRC becomes bottleneck: Implement table-based lookup
- If receive parsing is slow: Add hardware buffering
- If bus is congested: Implement transaction scheduling

### 13. Hardware CRC Support (When Available)
- Remove software CRC functions
- Interface with hardware CRC engine
- Performance gain: ~1-2 µs per packet

---

## 🧪 Testing Checklist

Before Moving Forward:
- [ ] Compile successful (asm.hex created)
- [ ] Logic analyzer connected
- [ ] USB test program running
- [ ] SYNC bytes visible
- [ ] PID bytes visible
- [ ] Token bytes visible (address + endpoint)
- [ ] CRC5 values present (byte 2)
- [ ] Data packets visible
- [ ] CRC16 values visible (last 2 bytes)

For Device Testing:
- [ ] USB device physically connected
- [ ] Device powered (if needed)
- [ ] Logic analyzer monitoring D+/D-
- [ ] Response timeouts monitored
- [ ] Error conditions handled gracefully

---

## 📖 Reference Documents

- [CRC_ADDITION_SUMMARY.md](CRC_ADDITION_SUMMARY.md) - What was added
- [BEFORE_AFTER_CRC.md](BEFORE_AFTER_CRC.md) - Comparison with before
- [USB_CRC_IMPLEMENTATION.md](USB_CRC_IMPLEMENTATION.md) - Algorithm details
- [USB_IMPLEMENTATION_SUMMARY.md](USB_IMPLEMENTATION_SUMMARY.md) - Full feature list
- [USB_QUICK_START.md](USB_QUICK_START.md) - Quick reference

---

## 💡 Tips & Troubleshooting

### Common Issues & Solutions

**No packets visible on logic analyzer:**
1. Check USB transceiver is powered
2. Verify D+ and D- are connected
3. Check FPGA programming completed
4. Verify test program is running (should see kprintf output)

**Packets visible but device doesn't respond:**
1. Verify CRC5 calculation (use online tool)
2. Verify CRC16 calculation
3. Check byte order (LSB first for CRC16)
4. Try a known-working USB device
5. Try a USB analyzer tool instead

**Device responds but packet parsing fails:**
1. Check SYNC byte detection (should be 0x80)
2. Check PID byte values
3. Verify byte order in received data
4. Add debug logging for each received byte

**CRC calculations don't match:**
1. Verify polynomial (0x05 for CRC5, 0xA001 for CRC16)
2. Verify initial values (0x1F and 0xFFFF)
3. Check bit order (LSB-first processing)
4. Use online CRC calculator to verify

---

## 🚀 Success Criteria

You'll know you're making progress when:

1. ✅ Logic analyzer shows valid USB packets
2. ✅ Packet structure matches USB specification
3. ✅ CRC values are calculated and present
4. ✅ Device responds with handshake
5. ✅ Responses are parsed correctly
6. ✅ Multiple packets can be transmitted in sequence
7. ✅ Bus reset sequence works
8. ✅ Device enumeration succeeds
9. ✅ Device descriptors can be read
10. ✅ Multiple devices can be supported

---

## 📝 Notes

- Keep copies of logic analyzer captures for analysis
- Document any deviations from USB spec encountered
- Track performance metrics (latency, throughput, errors)
- Build test suite for regression testing
