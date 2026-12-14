`timescale 1ns/1ps
interface noc_if(input bit clk);
    bit reset=1;
    bit [3:0] inject,inject_vc,accept;
    bit [127:0] in_flit;
    logic [3:0] ready,eject,eject_vc;
    logic [127:0] out_flit;
endinterface

package noc_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    class observed extends uvm_sequence_item;
        `uvm_object_utils(observed)
        int dst,vc;
        bit [31:0] data;
        function new(string name="observed"); super.new(name); endfunction
    endclass
    class scoreboard extends uvm_subscriber #(observed);
        `uvm_component_utils(scoreboard)
        bit [31:0] words[161][8];
        int ports[161],lanes[161],next_word[161];
        int checked,packets;
        function new(string name,uvm_component parent); super.new(name,parent); endfunction
        function void write(observed tr);
            int tag,idx;
            tag=tr.data[25:6]; idx=tr.data[5:0];
            if(tag<1 || tag>160 || idx>7) `uvm_fatal("TAG","illegal id or offset")
            if(idx!=next_word[tag] || tr.dst!=ports[tag] || tr.vc!=lanes[tag] ||
               tr.data!=words[tag][idx])
                `uvm_error("DELIVERY",$sformatf("tag=%0d seq=%0d",tag,idx))
            next_word[tag]++;
            checked++;
            if(tr.data[30]) packets++;
        endfunction
    endclass

    class mesh_test extends uvm_test;
        `uvm_component_utils(mesh_test)
        virtual noc_if vif;
        scoreboard sb;
        uvm_analysis_port #(observed) ap;
        function new(string name,uvm_component parent); super.new(name,parent); endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if(!uvm_config_db#(virtual noc_if)::get(this,"","vif",vif))
                `uvm_fatal("CONFIG","missing interface")
            sb=scoreboard::type_id::create("sb",this);
            ap=new("ap",this);
        endfunction
        function void connect_phase(uvm_phase phase);
            ap.connect(sb.analysis_export);
        endfunction
        task run_phase(uvm_phase phase);
            int fd,src,dst,vc,t,idx,i,n,cycle,stall;
            int limit[4],ptr[4];
            bit [31:0] payload[4][320],data;
            bit chan[4][320];
            bit [3:0] inputs,select_vc,sinks;
            bit [127:0] flits;
            observed tr;
            phase.raise_objection(this);
            fd=$fopen("build/uvm.txt","r");
            if(!fd) `uvm_fatal("FILE","missing trace")
            for(i=0;i<4;i++) begin limit[i]=0; ptr[i]=0; end
            while(!$feof(fd)) begin
                n=$fscanf(fd,"%d %d %d %h\n",src,dst,vc,data);
                if(n!=4) `uvm_fatal("TRACE","bad row")
                t=data[25:6]; idx=data[5:0];
                sb.words[t][idx]=data; sb.ports[t]=dst; sb.lanes[t]=vc;
                payload[src][limit[src]]=data; chan[src][limit[src]]=vc;
                limit[src]++;
            end
            $fclose(fd);
            repeat(4) @(negedge vif.clk);
            vif.reset=0; stall=0;
            for(cycle=0;cycle<1500;cycle++) begin
                inputs=0; select_vc=0; sinks=0; flits=0;
                for(i=0;i<4;i++) begin
                    sinks[i]=(cycle+3*i)%13>=4;
                    if(ptr[i]<limit[i]) begin
                        inputs[i]=1; select_vc[i]=chan[i][ptr[i]];
                        flits[32*i+:32]=payload[i][ptr[i]];
                    end
                end
                vif.inject=inputs; vif.inject_vc=select_vc;
                vif.accept=sinks; vif.in_flit=flits;
                @(posedge vif.clk);
                for(i=0;i<4;i++) begin
                    if(inputs[i] && vif.ready[i]) ptr[i]++;
                    if(inputs[i] && !vif.ready[i]) stall++;
                    if(vif.eject[i]) begin
                        if(!sinks[i]) `uvm_fatal("STALL","sink blocked")
                        tr=new();
                        tr.data=vif.out_flit[32*i+:32]; tr.dst=i; tr.vc=vif.eject_vc[i];
                        if($test$plusargs("corrupt") && sb.checked==7) tr.vc^=1;
                        ap.write(tr);
                    end
                end
                @(negedge vif.clk);
            end
            if(sb.packets!=160 || sb.checked!=720 || stall==0)
                `uvm_fatal("TOTAL","traffic incomplete or no backpressure")
            `uvm_info("TOTAL",$sformatf("packets=%0d flits=%0d stalls=%0d",sb.packets,sb.checked,stall),UVM_LOW)
            phase.drop_objection(this);
        endtask
    endclass
endpackage

module top;
    import uvm_pkg::*;
    import noc_pkg::*;
    bit clk;
    always #5 clk=~clk;
    noc_if bus(clk);
    mesh #(.SIDE(2),.VCS(2),.DEPTH(4)) dut(.clk(clk),.reset(bus.reset),.adaptive(1'b1),
        .inject(bus.inject),.inject_vc(bus.inject_vc),.accept(bus.accept),.in_flit(bus.in_flit),
        .ready(bus.ready),.eject(bus.eject),.eject_vc(bus.eject_vc),.out_flit(bus.out_flit),
        .used_slots(),.blocked(),.alternate(),.links(),.link_data());
    initial begin
        uvm_config_db#(virtual noc_if)::set(null,"uvm_test_top","vif",bus);
        run_test("mesh_test");
    end
    initial begin #50000; $fatal(1,"timeout"); end
endmodule
