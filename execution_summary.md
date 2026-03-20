Complete framework is built. Here's what you have:                                                                                                                        
                                          
  Framework Summary                                                                                                                                                                                         
                                  
  H_v1_CROC_Horcrux/                                                                                                                                                                                        
  ├── Makefile                          ← Master automation (19 targets)                                                                                                                                    
  ├── rtl/                              ← H_v1 coprocessor RTL (3,515 LUTs)                                                                                                                                 
  ├── tb/                                                                                                                                                                                                   
  │   ├── tb_h_v1.sv                    ← iverilog testbench (15/15 PASS)                                                                                                                                   
  │   └── tb_h_v1_xsim.sv              ← Vivado xsim testbench                                                                                                                                              
  ├── sw/mlkem/                                                                                                                                                                                             
  │   ├── mlkem_ise.h                   ← ISE inline asm macros (36 instructions)                                                                                                                           
  │   └── mlkem_test.c                  ← ML-KEM test program (10 tests)                                                                                                                                    
  ├── fpga/cw305/                                                                                                                                                                                           
  │   ├── src/                                                                                                                                                                                              
  │   │   ├── h_v1_cw305_top.sv        ← CW305 board wrapper + test FSM                                                                                                                                     
  │   │   ├── cw305_usb_reg_fe.sv      ← USB register frontend                                                                                                                                              
  │   │   └── cw305.xdc                ← Pin constraints                                                                                                                                                    
  │   └── scripts/                                                                                                                                                                                          
  │       └── build_cw305.tcl           ← Vivado synth+impl+bitstream                                                                                                                                       
  ├── fi/                                                                                                                                                                                                   
  │   └── run_fi_campaign.py            ← ChipWhisperer FI campaign                                                                                                                                         
  └── readback/                                                                                                                                                                                             
      ├── vivado_readback.tcl           ← JTAG-HS3 bitstream readback                                                                                                                                       
      └── compare_bitstreams.py         ← Golden vs faulty comparison
                                                                                                                                                                                                            
  Makefile Targets (Complete Pipeline)
                                                                                                                                                                                                            
  make sim              ← iverilog simulation (15/15 PASS) ✓                                                                                                                                                
  make xsim             ← Vivado xsim simulation                                                                                                                                                            
  make bitstream        ← Synthesis + implementation + bitstream                                                                                                                                            
  make program          ← Program CW305 via USB (DIP S1=111)                                                                                                                                                
  make test             ← Run ML-KEM test on hardware                                                                                                                                                       
  make readback-golden  ← JTAG readback golden (DIP S1=101)                                                                                                                                                 
  make glitch           ← Fault injection campaign                                                                                                                                                          
  make readback-faulted ← JTAG readback after FI (DIP S1=101)                                                                                                                                               
  make compare          ← Golden vs faulty analysis                                                                                                                                                         
  make rootcause        ← Map bit-flips to H_v1 modules
  make pipeline         ← Run full pipeline end-to-end                                                                                                                                                      
                  
  Next Steps (on hardware)                                                                                                                                                                                  
                  
  cd /media/dillibabu/PortableSSD/claudecode/PQC/H_v1_CROC_Horcrux                                                                                                                                          
                                                                                                                                                                                                            
  # 1. Simulate                                                                                                                                                                                             
  make sim                    # Already verified: 15/15 PASS                                                                                                                                                
                                                                                                                                                                                                            
  # 2. Build bitstream                                                                                                                                                                                      
  make bitstream              # Vivado synthesis + implementation                                                                                                                                           
                                                                                                                                                                                                            
  # 3. Deploy to CW305                                                                                                                                                                                      
  make program                # DIP S1=111, programs via USB                                                                                                                                                
                                                                                                                                                                                                            
  # 4. Verify on board                                                                                                                                                                                      
  make test                   # Runs 10 ML-KEM ISE tests                                                                                                                                                    
                                                                                                                                                                                                            
  # 5. Golden readback
  make readback-golden        # DIP S1=101, JTAG-HS3 capture                                                                                                                                                
                                                                                                                                                                                                            
  # 6. Fault injection                                                                                                                                                                                      
  make glitch                 # DIP S1=111, CW-Lite clock glitch                                                                                                                                            
                                                                                                                                                                                                            
  # 7. Faulted readback
  make readback-faulted       # DIP S1=101, BEFORE power cycle!                                                                                                                                             
                                                                                                                                                                                                            
  # 8. Root cause                                                                                                                                                                                           
  make compare                # Golden vs faulty bit-flip analysis                                                                                                                                          
  make rootcause              # Map to H_v1 ISE modules                                                                                                                                                     
                                                            
