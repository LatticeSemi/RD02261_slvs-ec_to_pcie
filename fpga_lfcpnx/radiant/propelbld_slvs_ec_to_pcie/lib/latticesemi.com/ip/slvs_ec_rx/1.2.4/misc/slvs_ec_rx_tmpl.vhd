component slvs_ec_rx is
    port(
        reset_n_i: in std_logic;
        refclk_n_i: in std_logic;
        refclk_p_i: in std_logic;
        mpcs_clkin_i: in std_logic;
        mpcs_pwrdn_i: in std_logic_vector(1 downto 0);
        d_n_i: in std_logic_vector(3 downto 0);
        d_p_i: in std_logic_vector(3 downto 0);
        pixel_clk_i: in std_logic;
        setup_i: in std_logic;
        mpcs_ready_o: out std_logic;
        ready_o: out std_logic;
        pyld_err_flag_o: out std_logic;
        apb_pclk_i: in std_logic;
        apb_preset_n_i: in std_logic;
        apb_psel_i: in std_logic;
        apb_paddr_i: in std_logic_vector(31 downto 0);
        apb_pwdata_i: in std_logic_vector(31 downto 0);
        apb_pwrite_i: in std_logic;
        apb_penable_i: in std_logic;
        apb_pready_o: out std_logic;
        apb_prdata_o: out std_logic_vector(31 downto 0);
        axis_vid_tready_i: in std_logic;
        axis_vid_tvalid_o: out std_logic;
        axis_vid_tdata_o: out std_logic_vector(31 downto 0);
        axis_vid_tuser_o: out std_logic_vector(1 downto 0);
        axis_vid_tlast_o: out std_logic
    );
end component;

__: slvs_ec_rx port map(
    reset_n_i=>,
    refclk_n_i=>,
    refclk_p_i=>,
    mpcs_clkin_i=>,
    mpcs_pwrdn_i=>,
    d_n_i=>,
    d_p_i=>,
    pixel_clk_i=>,
    setup_i=>,
    mpcs_ready_o=>,
    ready_o=>,
    pyld_err_flag_o=>,
    apb_pclk_i=>,
    apb_preset_n_i=>,
    apb_psel_i=>,
    apb_paddr_i=>,
    apb_pwdata_i=>,
    apb_pwrite_i=>,
    apb_penable_i=>,
    apb_pready_o=>,
    apb_prdata_o=>,
    axis_vid_tready_i=>,
    axis_vid_tvalid_o=>,
    axis_vid_tdata_o=>,
    axis_vid_tuser_o=>,
    axis_vid_tlast_o=>
);
