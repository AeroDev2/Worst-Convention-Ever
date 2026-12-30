-- Worst Convention Ever | editable food service menus | Economy v1.0.5
-- Pick: choose the correct ingredient from Options. Target is in the ticket.
-- Timing: hit the labeled button during [Min, Max] seconds after step starts.
-- Count: add each required ingredient the exact specified number of times.
-- The server selects a recipe, owns progress, enforces timing and pays wages.
local cups={"Small cup","Large cup","Iced cup"}
local coffee={"Espresso","Decaf","Cold brew"}
local milk={"Whole milk","Oat milk","No milk"}
local flavors={"Vanilla","Caramel","No syrup","Chocolate"}
local grill={"Burger patty","Hot dog","Veggie patty"}
local buns={"Burger bun","Hot dog bun","Lettuce wrap"}
local toppings={"Cheese","Pickles","Ketchup","Mustard","Onions","Lettuce"}
local fillings={"Chicken","Beans","Beef","Lettuce","Cheese","Salsa","Guacamole","Onions"}
local wraps={"Flour tortilla","Corn tortilla","Bowl"}
local function pick(prompt,target,options)
    return {Kind="Pick",Prompt=prompt,Target=target,Options=options}
end
local function timing(prompt,action,min,max)
    return {Kind="Timing",Prompt=prompt,Action=action,Min=min,Max=max}
end
local function count(prompt,needs,options)
    return {Kind="Count",Prompt=prompt,Needs=needs,Options=options}
end
local function drink(name,cup,base,dairy,flavor,pay)
    return {Name=name,Pay=pay,Steps={
        pick("Choose the cup",cup,cups),
        pick("Select the coffee",base,coffee),
        timing("Brew the drink","Stop brewing",3.4,5.1),
        pick("Add milk (or skip)",dairy,milk),
        pick("Add flavor (or skip)",flavor,flavors),
        timing("Finish the drink","Stop pouring",2.6,4.2),
    }}
end
local function meal(name,protein,bun,needs,pay)
    return {Name=name,Pay=pay,Steps={
        pick("Put the right food on the grill",protein,grill),
        timing("Cook the first side","Flip",3.5,5.1),
        timing("Cook the second side","Take off grill",3,4.7),
        pick("Select the bread or wrap",bun,buns),
        count("Add exactly the requested toppings",needs,toppings),
    }}
end
local function taco(name,wrap,needs,pay)
    return {Name=name,Pay=pay,Steps={
        pick("Choose the container",wrap,wraps),
        count("Build the order, one scoop at a time",needs,fillings),
        timing("Warm the order","Take off warmer",3.2,5),
        timing("Finish packing","Seal package",2.4,4.1),
    }}
end
return {
    coffee={Name="Convention Coffee",Open=0,Close=0,MinOrderSeconds=16,OrderSeconds=38,Tip=6,
        Recipes={
            drink("The Obligatory Latte","Large cup","Espresso","Whole milk","Vanilla",19),
            drink("Administrative Iced Coffee","Iced cup","Cold brew","Oat milk","Caramel",22),
            drink("Depressingly Decaf","Small cup","Decaf","No milk","No syrup",18),
            drink("Unreasonably Large Mocha","Large cup","Espresso","Oat milk","Chocolate",24),
            drink("Coffee With No Further Instructions","Small cup","Espresso","Whole milk","No syrup",19),
        }},
    grill={Name="Questionable Grill",Open=0,Close=0,MinOrderSeconds=18,OrderSeconds=42,Tip=6,
        Recipes={
            meal("Standard Issue Burger","Burger patty","Burger bun",{Cheese=1,Pickles=2,Ketchup=1},24),
            meal("Unregistered Hot Dog","Hot dog","Hot dog bun",{Mustard=1,Onions=2},21),
            meal("Almost A Salad","Veggie patty","Lettuce wrap",{Lettuce=2,Onions=1,Cheese=1},26),
            meal("Burger With Excessive Pickles","Burger patty","Burger bun",{Pickles=3,Mustard=1,Cheese=1},27),
            meal("Officially Unofficial Cheeseburger","Burger patty","Burger bun",{Cheese=2,Ketchup=1},22),
        }},
    taco={Name="Unlicensed Taco Truck",Open=0,Close=0,MinOrderSeconds=18,OrderSeconds=42,Tip=6,
        Recipes={
            taco("Taco of Unclear Purpose","Corn tortilla",{Chicken=2,Cheese=1,Salsa=1},22),
            taco("The Financially Responsible Bowl","Bowl",{Beans=2,Lettuce=2,Salsa=1},24),
            taco("Structural Integrity Incident","Flour tortilla",{Beef=2,Cheese=2,Guacamole=1,Onions=1},27),
            taco("Suspiciously Green Taco","Corn tortilla",{Beans=1,Lettuce=2,Guacamole=1},22),
            taco("Extra Everything (Almost)","Bowl",{Chicken=1,Beans=1,Cheese=1,Salsa=2,Onions=1},27),
        }},
}
