import 'package:flutter/material.dart';
class BasicAppbar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title,action;final Color? backgroundColor;final bool hideBack;
  const BasicAppbar({super.key,this.title,this.action,this.backgroundColor,this.hideBack=false});
  @override Widget build(BuildContext context)=>AppBar(title:title,backgroundColor:backgroundColor,automaticallyImplyLeading:!hideBack,actions:[if(action!=null)action!]);
  @override Size get preferredSize=>const Size.fromHeight(72);
}
