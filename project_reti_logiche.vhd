library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity project_reti_logiche is
    port ( 
        i_clk : in STD_LOGIC;
        i_rst : in STD_LOGIC;
        i_start : in STD_LOGIC;
        i_add : in STD_LOGIC_VECTOR(15 downto 0);
           
        o_done : out STD_LOGIC;
           
        o_mem_addr : out STD_LOGIC_VECTOR(15 downto 0);
        i_mem_data : in STD_LOGIC_VECTOR(7 downto 0);
        o_mem_data : out STD_LOGIC_VECTOR(7 downto 0);
        o_mem_we : out STD_LOGIC;
        o_mem_en : out STD_LOGIC
    );
end project_reti_logiche;

architecture Behavioral of project_reti_logiche is
type STATO is (RST, PR, MRW, PS);
type array_coeff is array(0 to 6) of std_logic_vector(7 downto 0);

signal state : STATO;
signal par_idx : unsigned(7 downto 0);
signal coeff_idx : integer range 0 to 6 := 0;

signal K : STD_LOGIC_VECTOR(15 downto 0);
signal S : STD_LOGIC;
signal coeff : array_coeff;

begin 
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then 
            -- RESET
            state <= RST;
            o_done <= '0';
            o_mem_addr <= (others => '0');
            o_mem_data <= (others => '0');
            o_mem_we <= '0';
            o_mem_en <= '0';
        elsif rising_edge(i_clk) then
            if i_start = '1' then
                --o_mem_addr <= std_logic_vector(unsigned(i_add) + 1);
                --o_mem_en <= '1';
                if state = RST then -- RESET
                    state <= PR;
                    par_idx <= (others => '0');
                elsif state = PR then -- Parameter Read
                    o_mem_addr <= std_logic_vector(unsigned(i_add) + par_idx);
                    o_mem_en <= '1';
                    state <= MRW;
                elsif state = MRW then -- Memory Read Wait
                    state <= PS;
                elsif state = PS then -- Parameter Save
                    if par_idx = 0 then
                        K(15 downto 8) <= i_mem_data;
                        K(7 downto 0) <= (others => '0');
                    elsif par_idx = 1 then
                        K(7 downto 0) <= i_mem_data;
                    elsif par_idx = 2 then
                        S <= i_mem_data(0);
                        if S = '1' then
                            par_idx <= to_unsigned(9, 8);
                        end if;
                    elsif par_idx > 2 and coeff_idx < 7 then
                        coeff(coeff_idx) <= i_mem_data;
                        coeff_idx <= coeff_idx + 1;
                    else
                        o_done <= '1';
                    end if;
                    state <= PR;
                    par_idx <= par_idx + 1;
                end if;
            end if;
        end if;
    
    end process;

end Behavioral;
