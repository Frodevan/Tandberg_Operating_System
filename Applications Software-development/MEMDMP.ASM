;//////////////////////////////////////////////////////////////////////////////
;//
;//     MEMDMP - Dump memory-blocks to Intel Absolute Binary format
;//
;//         Extra parameters:
;//
;//             [$<start>,<end>[,<entry>]]
;//
;//                 start       Start address in hexadecimal
;//                 end         End address (inclusive) in hexadecimal
;//                 entry       Entry-point for code execution
;//
;//
;//         Dumps blocks of memory to file in Intel Absolute Binary format. This
;//         file can later be loaded or run as a program through TOS. If input is
;//         not specified as extra parameters, it will be prompted for during
;//         runtime. The output file is specified by the SO assignement.
;//
;//         If an entry address is not provided as extra parameters, additional
;//         input will be prompted for by the program. The input for the last block
;//         to be dumped must contain the entry-point argument.
;//
;//
;//         Input:
;//
;//             <start>,<end>[\n<start>,<end>[\n<start>,<end>[...]]],<entry>\n
;//
;//                 start       Start address in hexadecimal
;//                 end         End address (inclusive) in hexadecimal
;//                 entry       Entry-point for code execution
;//
;//
;//         NOTE: Device-file SO is not verified to be set in advance, and should
;//               be set to a block-device file by the user (filesystem file). The
;//               program will check for settings that are unique to this type of
;//               file, to determine if data can be buffered in sectors before
;//               being written or not.
;//
;//         NOTE: The program does not distinguish between comma or space when
;//               parsing through input. These can be used interchangingly.
;//
;//
;//         Changelog:
;//
;//             1.2: Entry at 0x2000
;//
;//                 -> First version I have
;//
;//             1.5: Entry at 0x2000
;//
;//                 -> Checks CI and SO file type before starting
;//                 -> Rewrites most of the program to account for different types
;//                    of destination
;//                 -> Adds verification of data dumped to floppy disk
;//                 -> Adds support for multiple blocks to be dumped at once
;//                 -> Adds support for custom entry-point
;//                 -> Prints prompt if no command line arguments
;//                 -> Uses local algorithm for converting hexadecimal to binary,
;//                    instead of TOS API call. This local implementation supports
;//                    lowercase input.
;//
;//             1.6: Entry at 0x2000
;//
;//                 -> Version ID written to 0x2700
;//
;//             1.7: Entry at 0x2000
;//
;//                 -> Uses TOS device-files for text output, instead of XMON API
;//
;//             2.0a: Entry at 0x2800
;//
;//                 -> Removes special handling of different types of destination
;//                 -> Removes verification of data dumped
;//


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Defines
;//
;//////////////////////////////////////////////////////////////////////////////

;
; ASCII control characters
;
NULL        EQU     000H        ; Null character
BEL         EQU     007H        ; Bell (short beep)
LF          EQU     00AH        ; Line Feed
CR          EQU     00DH        ; Cartridge Return

;
; XMON and TOS system data
;
SIGNATURE   EQU     02700H      ; Program signature

;
; TOS system calls
;
OUTCHAR     EQU     0FD0CH      ; Output single character
GET         EQU     0FD0FH      ; Input string, inclusive CR

;
; TOS standard files
;
CI_FCB      EQU     0FF00H      ; Console input abstract file FCB pointer
CO_FCB      EQU     0FF02H      ; Console output abstract file FCB pointer
SO_FCB      EQU     0FF06H      ; Standard output abstract file FCB pointer


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Signature
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         SIGNATURE
        DB          'MEMDMP'
        DB          '200'


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Main program
;//
;//////////////////////////////////////////////////////////////////////////////

        ORG         02800H
start:
        ;
        ; Save stack pointer, for breaking out of program from subroutines
        ;
        LXI         H,00000H
        DAD         SP
        SHLD        stack_pointer_backup
        ;
        ; Check CI device type
        ;
        LHLD        CI_FCB
        MOV         A,M
        CPI         4
        JNZ         user_input_prompt
        ;
        ; If type is buffered input, then peek at the pending character
        ;
        INX         H
        INX         H
        MOV         E,M             ; CI_FCB + FCB_BUFIDX
        INX         H
        MOV         D,M
        PUSH        D
        INX         H
        INX         H
        INX         H
        MOV         E,M             ; CI_FCB + FCB_BUFPTR
        INX         H
        MOV         D,M
        POP         H
        DAD         D
        MOV         A,M
        ;
        ; Skip printing user prompt if command line arguments are provided
        ;
        CPI         LF
        JNZ         parse_prompt_input


;//////////////////////////////////////

        ;
        ; Prompt for block to dump
        ;
user_input_prompt:
        LXI         H,user_prompt_str
new_prompt_attempt:
        CALL        print_str
parse_prompt_input:
        ;
        ; Get whole input line in one go
        ;
        LXI         D,input_str
        LHLD        CI_FCB
        CALL        GET
        RC
        ;
        ; Get start address of next memory block and verify deliminer
        ;
        LXI         D,input_str
        CALL        ascii_hex_to_bin
        JC          invalid_input
        SHLD        mem_block_start_address
        CPI         ','
        JNZ         invalid_input
        ;
        ; Get end address of next memory block
        ;
        CALL        ascii_hex_to_bin
        SHLD        mem_block_end_address
        STA         final_block_flag
        ;
        ; Check if the entry-point is given, indicating the last block to dump
        ;
        CPI         CR
        JZ          verify_input
        CPI         ','
        JNZ         invalid_input
        ;
        ; Get entry-point address
        ;
        CALL        ascii_hex_to_bin
        JC          invalid_input
        SHLD        entry_point_address
        CPI         CR
        JZ          verify_input
invalid_input:
        LXI         H,invalid_input_str
        JMP         new_prompt_attempt

verify_input:
        ;
        ; Make sure block end address is after starting address
        ;
        LHLD        mem_block_end_address
        XCHG
        LHLD        mem_block_start_address
        MOV         A,H
        CMP         D
        JC          dump_mem_block
        JNZ         invalid_input
        MOV         A,E
        CMP         L
        JC          invalid_input


;//////////////////////////////////////

        ;
        ; Dump one memory block to file
        ;
dump_mem_block:
        ;
        ; Subtract start address from end address to get length
        ;
        MOV         A,H
        CMA
        MOV         H,A
        MOV         A,L
        CMA
        MOV         L,A
        DAD         D
        INX         H
        ;
        ; Add one since end address is inclusive
        ;
        INX         H
        ;
        ; Write length to file, as a part of a block header
        ;
        MOV         A,L
        CALL        write_byte
        MOV         A,H
        CALL        write_byte
        ;
        ; Write block address to file, as a part of a block header
        ;
        LDA         mem_block_start_address
        CALL        write_byte
        LDA         mem_block_start_address + 1
        CALL        write_byte
        ;
        ; Prepare to dump the data in the memory block
        ;
        LHLD        mem_block_end_address
        XCHG
        LHLD        mem_block_start_address
        ;
        ; Dump memory to file until HL pointer is at end address
        ;
dump_one_byte:
        MOV         A,M
        CALL        write_byte
        MOV         A,D
        CMP         H
        JNZ         dump_next_byte
        MOV         A,E
        CMP         L
        JZ          mem_block_dump_done
dump_next_byte:
        INX         H
        JMP         dump_one_byte

mem_block_dump_done:
        ;
        ; Check if this is the final block in the dump, or if there's more
        ;
        LDA         final_block_flag
        CPI         CR
        JZ          user_input_prompt
        ;
        ; Write final entry-address header
        ;
        MVI         A,000H
        CALL        write_byte
        CALL        write_byte
        LDA         entry_point_address
        CALL        write_byte
        LDA         entry_point_address + 1
        CALL        write_byte


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Break out of program from anywhere
        ;
break_quit_program:
        LHLD        stack_pointer_backup
        SPHL
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Subroutines
;//
;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Print string pointed to by HL
        ;
print_str:
        MOV         A,M
        ANA         A
        RZ
        PUSH        H
        LHLD        CO_FCB
        CALL        OUTCHAR
        JC          break_quit_program
        POP         H
        INX         H
        JMP         print_str


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Convert ASCII hexadecimal string pointed to by DE to binary in HL
        ;
ascii_hex_to_bin:
        LXI         H,0
scan_for_hex_nr:
        LDAX        D
        INX         D
        CPI         ' '
        JZ          scan_for_hex_nr
        CPI         ','
        JZ          scan_for_hex_nr
        JMP         parse_hex_char


;//////////////////////////////////////

parse_next_hex_char:
        ;
        ; Advance to next character, and check for possible deliminator
        ;
        LDAX        D
        INX         D
        CPI         ','
        RZ
parse_hex_char:
        ;
        ; Check for end of hex number
        ;
        CPI         CR
        RZ
        ;
        ; Treat space as deliminator between numbers
        ;
        CPI         ' '
        JNZ         verify_hex_char
        MVI         A,','
        RET

verify_hex_char:
        ;
        ; Check for char within hex range
        ;
        CPI         '0'
        RC
        CPI         '9'+1
        JC          numeric_to_bin
        CPI         'A'
        RC
        CPI         'F'+1
        JC          hex_alpha_adjust
        CPI         'a'
        RC
        CPI         'f'+1
        JC          hex_alpha_case_adjust
        STC
        RET

        ;
        ; Convert hex digit to binary
        ;
hex_alpha_case_adjust:
        SUI         'a' - 'A'
hex_alpha_adjust:
        SUI         'A' - ('9'+1)
numeric_to_bin:
        SUI         '0'
        ;
        ; Shift converted digit into binary result
        ;
        DAD         H
        DAD         H
        DAD         H
        DAD         H
        ADD         L
        MOV         L,A
        JMP         parse_next_hex_char


;//////////////////////////////////////////////////////////////////////////////

        ;
        ; Write byte in A to output file in SO
        ;
write_byte:
        PUSH        H
        LHLD        SO_FCB
        CALL        OUTCHAR
        POP         H
        JC          break_quit_program
        RET


;//////////////////////////////////////////////////////////////////////////////
;//
;//     Strings and data
;//
;//////////////////////////////////////////////////////////////////////////////

invalid_input_str:
        DB          '?',BEL,CR,LF
user_prompt_str:
        DB          '>',NULL

final_block_flag:
        DS          1

stack_pointer_backup:
        DS          2
mem_block_start_address:
        DS          2
mem_block_end_address:
        DS          2
entry_point_address:
        DS          2

input_str:
        DS          80
