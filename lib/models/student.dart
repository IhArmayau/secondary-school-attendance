import 'dart:io';

enum IdCardStyle { vertical, horizontal }

class Teacher {
  String name; String username; String password;
  List<String> assignedClasses; List<String> assignedSubjects;
  bool isClassTeacher;
  Teacher({required this.name, required this.username, required this.password, required this.assignedClasses, required this.assignedSubjects, this.isClassTeacher=false});
}

class Student {
  String name; String admissionNo; String studentClass; String gender; String parentPhone; String teacherNote; String teacherRemark; String? photoPath;
  String classTeacherComment; String principalComment;
  Student({required this.name, required this.admissionNo, required this.studentClass, this.gender='Male', this.parentPhone='', this.teacherNote='', this.teacherRemark='', this.photoPath, this.classTeacherComment='', this.principalComment=''});
}
